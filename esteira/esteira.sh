#!/usr/bin/env bash
# Esteira: uma task do tasks.md vira um branch com portões verdes e revisado, sem
# ninguém olhando. O executor (claude -p) trabalha num worktree com banco descartável;
# os portões rodam aqui fora; os revisores leem o diff; reprovação volta para o mesmo
# executor com --resume, motivo e evidência. Nada vai para a main: ela lê o relatório
# e decide.
#
# uso, da raiz do projeto: esteira.sh <fatia> <task> [modelo]    ex.: esteira.sh 033 T004
# ajustes: RODADAS=3 ORCAMENTO_POR_CHAMADA=3 TETO=8 (US$ desta execução)
# mais uma volta num branch que já passou (pedido dela depois de ler o relatório):
#   CONTINUAR="o que consertar" esteira.sh 033 T004
#
# O que é do projeto (portões, banco, env, revisores) mora em .claude/esteira.sh do
# projeto; o modelo comentado é projeto.exemplo.sh, ao lado deste arquivo.
set -euo pipefail
export LC_NUMERIC=C

AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(git rev-parse --show-toplevel)
[ -f "$RAIZ/.claude/esteira.sh" ] || { echo "falta $RAIZ/.claude/esteira.sh (modelo: $AQUI/projeto.exemplo.sh)"; exit 1; }
# Padrões que o projeto pode trocar.
PASTA_DE_TRABALHO=.
LINKAR=(); COPIAR=(); INSTAVEIS=()
IMAGEM_DO_BANCO=postgres:17-alpine
REVISORES=(mona-dev:revisor-compliance mona-dev:revisor-migration mona-dev:revisor-performance)
PROMPT_EXECUTOR=$AQUI/prompt-executor.md
PERMISSOES_EXECUTOR=$AQUI/permissoes-executor.json
PERMISSOES_REVISOR=$AQUI/permissoes-revisor.json
NOTAS_DO_EXECUTOR=""
ambiente_de_teste() { export DATABASE_URL="$1" DATABASE_URL_TESTE="$1"; }
preparar_banco() { :; }
arquivo_de_tasks() { ls -d specs/"$1"-*/tasks.md | head -1; }
source "$RAIZ/.claude/esteira.sh"

FATIA=${1:?uso: esteira.sh <fatia> <task> [modelo]}
TASK=${2:?uso: esteira.sh <fatia> <task> [modelo]}
MODELO=${3:-sonnet}
RODADAS=${RODADAS:-3}
ORCAMENTO_POR_CHAMADA=${ORCAMENTO_POR_CHAMADA:-3}
TETO=${TETO:-8}

ID=$(echo "$FATIA-$TASK" | tr '[:upper:]' '[:lower:]')
BRANCH=esteira/$ID
WT=$RAIZ/.claude/worktrees/esteira-$ID
REL=$RAIZ/.claude/esteira/$ID
BANCO=esteira-$ID
ARQ=$(cd "$RAIZ" && arquivo_de_tasks "$FATIA")
CONTINUAR=${CONTINUAR:-}

diz() { echo "[$(date +%H:%M:%S)] $*"; }
morre() { diz "parou: $*"; exit 1; }

# --- antes de gastar ---------------------------------------------------------------

claude auth status >/dev/null 2>&1 || morre "o claude não está logado (claude auth login)"
command -v jq >/dev/null || morre "falta o jq"
grep -q "\*\*$TASK\*\*" "$RAIZ/$ARQ" || morre "$TASK não está em $ARQ"
if [ -n "$CONTINUAR" ]; then
  [ -d "$WT" ] && [ -s "$REL/sessao" ] && [ -s "$REL/base" ] || morre "não há esteira de $FATIA $TASK para continuar"
  [ -z "$(git -C "$WT" status --porcelain)" ] || morre "o worktree tem mudança sem foto; confira antes de continuar"
  BASE=$(cat "$REL/base")
else
  git -C "$RAIZ" show-ref -q "refs/heads/$BRANCH" && morre "o branch $BRANCH já existe; apague, leve ou use CONTINUAR"
  [ -e "$WT" ] && morre "o worktree $WT já existe"
  BASE=$(git -C "$RAIZ" rev-parse HEAD)
fi

mkdir -p "$REL"
# Worktree e relatório nunca entram no git do projeto.
for d in .claude/worktrees/ .claude/esteira/; do
  git -C "$RAIZ" check-ignore -q "$d" || echo "/$d" >> "$(git -C "$RAIZ" rev-parse --git-common-dir)/info/exclude"
done
diz "$FATIA $TASK em $MODELO, a partir de $(git -C "$RAIZ" log -1 --format="%h %s" "$BASE" | cut -c1-60)"

# --- worktree e banco --------------------------------------------------------------

if [ -z "$CONTINUAR" ]; then
  git -C "$RAIZ" worktree add -q -b "$BRANCH" "$WT" "$BASE"
  for p in "${LINKAR[@]}"; do ln -s "$RAIZ/$p" "$WT/$p"; done
  for p in "${COPIAR[@]}"; do cp -r "$RAIZ/$p" "$WT/$p"; done
  echo "$BASE" > "$REL/base"
fi

# Banco descartável por task, se o projeto usa (IMAGEM_DO_BANCO vazio: sem banco).
if [ -n "$IMAGEM_DO_BANCO" ]; then
  docker run -d --rm --name "$BANCO" -e POSTGRES_PASSWORD=esteira -p 127.0.0.1::5432 "$IMAGEM_DO_BANCO" >/dev/null
  trap 'docker stop "$BANCO" >/dev/null 2>&1 || true' EXIT
  PORTA=$(docker port "$BANCO" 5432/tcp | head -1 | sed 's/.*://')
  # Pelo TCP: na primeira subida a imagem aceita só o socket enquanto inicializa.
  until docker exec "$BANCO" pg_isready -h 127.0.0.1 -U postgres -q; do sleep 1; done
  url() { echo "postgresql://postgres:esteira@127.0.0.1:$PORTA/$1?schema=public"; }
  novo_banco() { docker exec "$BANCO" createdb -U postgres "$1"; }
else
  url() { echo ""; }
  novo_banco() { :; }
fi
no_worktree() { local db=$1; shift; (cd "$WT/$PASTA_DE_TRABALHO" && ambiente_de_teste "$(url "$db")" && "$@"); }

novo_banco executor
no_worktree executor preparar_banco > "$REL/banco-executor.log" 2>&1 || morre "a base não migra (banco-executor.log)"

# --- os três papéis ----------------------------------------------------------------

GASTO=0
SESSAO=$(cat "$REL/sessao" 2>/dev/null || true)
soma() { GASTO=$(awk -v a="$GASTO" -v b="${1:-0}" 'BEGIN{printf "%.2f", a+b}'); }
custo() { printf '%.2f' "$(jq -r '.total_cost_usd // 0' "$1" 2>/dev/null || echo 0)"; }

executor() { # rodada, texto
  local saida=$REL/executor-$1.json extra=()
  [ -n "$SESSAO" ] && extra=(--resume "$SESSAO")
  diz "executor, rodada $1"
  no_worktree executor claude -p "$2" "${extra[@]}" --model "$MODELO" \
    --settings "$PERMISSOES_EXECUTOR" --permission-mode dontAsk \
    --max-budget-usd "$ORCAMENTO_POR_CHAMADA" --output-format json \
    < /dev/null > "$saida" 2> "$REL/executor-$1.err" || true
  SESSAO=$(jq -r '.session_id // empty' "$saida" 2>/dev/null || true)
  [ -n "$SESSAO" ] || morre "o executor não respondeu (executor-$1.err)"
  echo "$SESSAO" > "$REL/sessao"
  soma "$(custo "$saida")"
  diz "executor: US\$ $(custo "$saida") (total US\$ $GASTO)"
}

# Só os arquivos de teste que falharam, sem cor.
falhas() { sed 's/\x1b\[[0-9;]*m//g' "$1" | grep -oE 'FAIL +[^ ]+\.(int-)?spec\.ts' | awk '{print $2}' | sort -u; }
so_instaveis() {
  local f achou=0
  for f in $(falhas "$1"); do
    achou=1
    printf '%s\n' "${INSTAVEIS[@]}" | grep -qxF "$f" || return 1
  done
  [ "$achou" = 1 ]
}
evidencia() {
  local limpo; limpo=$(sed 's/\x1b\[[0-9;]*m//g' "$1")
  echo "$limpo" | grep -E 'FAIL|Error|error|×|✗|expected|received' | head -60
  echo "..."
  echo "$limpo" | tail -30
}

portoes() { # rodada → 0 se passou; senão MOTIVO
  local db=portao$1 p nome cmd log
  novo_banco "$db"
  if ! no_worktree "$db" preparar_banco > "$REL/portao-$1-banco.log" 2>&1; then
    MOTIVO="O banco novo não sobe com as migrations:"$'\n'"$(tail -40 "$REL/portao-$1-banco.log")"
    return 1
  fi
  for p in "${PORTOES[@]}"; do
    nome=${p%%|*}; cmd=${p#*|}; log=$REL/portao-$1-${nome// /}.log
    diz "portão $nome"
    if no_worktree "$db" eval "$cmd" > "$log" 2>&1; then continue; fi
    if so_instaveis "$log"; then
      INSTAVEL+=("rodada $1, $nome: $(falhas "$log" | tr '\n' ' ')")
      diz "portão $nome: só os instáveis falharam, segue"
      continue
    fi
    MOTIVO="Portão $nome (\`$cmd\`, banco migrado do zero) falhou:"$'\n\n'"$(evidencia "$log")"
    diz "portão $nome reprovou"
    return 1
  done
}

fotografar() { # um commit só no branch, sempre a partir da base
  git -C "$WT" reset -q --soft "$BASE"
  git -C "$WT" add -A
  git -C "$WT" commit -q --allow-empty -m "esteira: $FATIA $TASK (rascunho para revisão; o commit da main é escrito na hora de levar)"
}

revisar() { # rodada → 0 se todos aprovaram; senão MOTIVO
  local r v pedido="Revise o diff $BASE..$BRANCH (task $TASK, $ARQ). Você está no worktree desse branch: a árvore de trabalho é o próprio branch."
  diz "revisores: ${REVISORES[*]}"
  for r in "${REVISORES[@]}"; do
    (cd "$WT" && claude -p "$pedido" --agent "$r" --settings "$PERMISSOES_REVISOR" \
      --permission-mode dontAsk --max-budget-usd 1.5 --output-format json \
      < /dev/null > "$REL/$r-$1.json" 2>/dev/null || true) &
  done
  wait
  MOTIVO=""; SEM_VEREDITO=()
  for r in "${REVISORES[@]}"; do
    soma "$(custo "$REL/$r-$1.json")"
    jq -r '.result // ""' "$REL/$r-$1.json" 2>/dev/null > "$REL/$r-$1.md" || true
    v=$(grep -m1 -oE 'VEREDITO: *(APROVADO|REPROVADO)' "$REL/$r-$1.md" | grep -oE 'APROVADO|REPROVADO' || echo "SEM VEREDITO")
    LINHAS+=("rodada $1 · $r: $v (US\$ $(custo "$REL/$r-$1.json"))")
    diz "$r: $v"
    case $v in
      REPROVADO) MOTIVO+=$'\n\n'"### $r"$'\n'"$(cat "$REL/$r-$1.md")" ;;
      APROVADO) ;;
      *) SEM_VEREDITO+=("$r") ;;
    esac
  done
  [ -z "$MOTIVO" ]
}

# --- a volta -----------------------------------------------------------------------

LINHAS=(); INSTAVEL=(); SEM_VEREDITO=(); RESULTADO=""
PEDIDO=$(sed -e "s|{PASTA}|$PASTA_DE_TRABALHO|g" -e "s|{BRANCH}|$BRANCH|g" -e "s|{TASK}|$TASK|g" \
  -e "s|{FATIA}|$FATIA|g" -e "s|{ARQUIVO_TASKS}|$ARQ|g" -e "s|{RAIZ}|$WT|g" "$PROMPT_EXECUTOR")
[ -n "$NOTAS_DO_EXECUTOR" ] && PEDIDO+=$'\n\n'"Deste projeto:"$'\n'"$NOTAS_DO_EXECUTOR"

# Continuando, a numeração segue a das voltas anteriores e o pedido é o dela.
primeira=1
if [ -n "$CONTINUAR" ]; then
  primeira=$(( $(ls "$REL"/executor-*.json | wc -l) + 1 ))
  PEDIDO="Mais uma rodada, pedida por quem revisa depois de ler o relatório:"$'\n\n'"$CONTINUAR"$'\n\n'"Conserte, cubra com teste e rode de novo as verificações."
fi
LIMITE=$((primeira + RODADAS - 1))
rodada=$primeira
executor $rodada "$PEDIDO"
while :; do
  # Sem nada fora da última foto: o executor não mexeu em nada nesta rodada.
  if [ -z "$(git -C "$WT" status --porcelain)" ]; then
    LINHAS+=("rodada $rodada · o executor não mudou nada")
    MOTIVO="REPROVADO (rodada $rodada de $LIMITE): nenhum arquivo mudou no worktree. Implemente a task; se uma permissão foi negada, refaça como comando simples, sem ';', '&&' ou '|'."
  elif portoes $rodada; then
    LINHAS+=("rodada $rodada · portões verdes")
    fotografar
    if revisar $rodada; then
      RESULTADO="aprovado"
      break
    fi
    MOTIVO="REPROVADO pelos revisores (rodada $rodada de $LIMITE). Conserte os itens [bloqueia]; os [aviso] ficam a seu critério. Depois rode de novo as verificações.$MOTIVO"
  else
    LINHAS+=("rodada $rodada · portão reprovou")
    MOTIVO="REPROVADO pelo portão externo (rodada $rodada de $LIMITE). Motivo e evidência:"$'\n\n'"$MOTIVO"$'\n\n'"Corrija a causa (não o teste) e rode de novo as verificações."
  fi
  echo "$MOTIVO" > "$REL/reprovacao-$rodada.md"
  rodada=$((rodada + 1))
  if [ $rodada -gt "$LIMITE" ]; then RESULTADO="esgotou as $RODADAS rodadas"; break; fi
  if awk -v a="$GASTO" -v t="$TETO" 'BEGIN{exit !(a>=t)}'; then RESULTADO="bateu o teto de US\$ $TETO"; break; fi
  executor $rodada "$MOTIVO"
done

# --- relatório ---------------------------------------------------------------------

ultima=$((rodada > LIMITE ? LIMITE : rodada))
{
  echo "# Esteira · $FATIA $TASK · $RESULTADO"
  echo
  echo "- modelo do executor: $MODELO · gasto: US\$ $GASTO · rodadas: $ultima"
  echo "- base: \`$BASE\` · branch: \`$BRANCH\` · worktree: \`$WT\`"
  echo
  echo "## Rodadas"
  printf -- '- %s\n' "${LINHAS[@]}"
  [ ${#INSTAVEL[@]} -gt 0 ] && { echo; echo "## Falhas toleradas (instáveis conhecidos)"; printf -- '- %s\n' "${INSTAVEL[@]}"; }
  [ ${#SEM_VEREDITO[@]} -gt 0 ] && { echo; echo "## Revisor sem veredito (ler à mão)"; printf -- '- %s\n' "${SEM_VEREDITO[@]}"; }
  echo
  echo "## O que os revisores disseram na última rodada"
  for r in "${REVISORES[@]}"; do
    [ -f "$REL/$r-$ultima.md" ] && { echo; echo "### $r"; cat "$REL/$r-$ultima.md"; }
  done
  echo
  echo "## O resumo do executor"
  echo
  jq -r '.result // "(sem resumo)"' "$REL/executor-$ultima.json" 2>/dev/null || echo "(sem resumo)"
  echo
  echo "## Para decidir"
  echo
  echo "- ver: \`git diff $BASE..$BRANCH\`"
  echo "- levar: \`git merge --squash $BRANCH\` e commit com mensagem de verdade"
  echo "- jogar fora: \`git worktree remove --force $WT && git branch -D $BRANCH\`"
} > "$REL/relatorio.md"

diz "$RESULTADO · US\$ $GASTO · relatório em $REL/relatorio.md"
[ "$RESULTADO" = "aprovado" ]
