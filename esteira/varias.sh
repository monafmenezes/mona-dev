#!/usr/bin/env bash
# Várias tasks da mesma fatia pela esteira ao mesmo tempo, cada uma no seu worktree,
# com o seu Postgres e a sua sessão. Todas partem do mesmo commit. No fim, um quadro
# com o resultado de cada uma e os arquivos que mais de uma tocou (levar uma muda a
# base da outra: leve uma, depois a outra com CONTINUAR ou de novo).
#
# uso, da raiz do projeto: varias.sh <fatia> <task> <task>... [modelo]
#   ex.: varias.sh 033 T006 T007 T008
# ajustes: PARALELO=3 (quantas de uma vez), e os da esteira.sh (RODADAS, TETO...).
set -uo pipefail
export LC_NUMERIC=C

AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(git rev-parse --show-toplevel)
FATIA=${1:?uso: varias.sh <fatia> <task> <task>... [modelo]}; shift
MODELO=sonnet; TASKS=()
for a in "$@"; do
  if [[ $a =~ ^[Tt][0-9]+$ ]]; then TASKS+=("$(echo "$a" | tr '[:lower:]' '[:upper:]')"); else MODELO=$a; fi
done
[ ${#TASKS[@]} -gt 0 ] || { echo "nenhuma task"; exit 1; }
PARALELO=${PARALELO:-3}
diz() { echo "[$(date +%H:%M:%S)] $*"; }

# Todas da mesma base: o HEAD de agora, que não pode mudar no meio.
[ -z "$(git -C "$RAIZ" status --porcelain --untracked-files=no)" ] || diz "aviso: há mudança sem commit na main; as esteiras partem do HEAD e não a veem"
BASE=$(git -C "$RAIZ" rev-parse --short HEAD)
INICIO=$(date -Iseconds)
diz "${#TASKS[@]} tasks da $FATIA em $MODELO, $PARALELO de cada vez, a partir de $BASE"

for t in "${TASKS[@]}"; do
  while [ "$(jobs -rp | wc -l)" -ge "$PARALELO" ]; do wait -n || true; done
  id=$(echo "$FATIA-$t" | tr '[:upper:]' '[:lower:]')
  (cd "$RAIZ" && "$AQUI/esteira.sh" "$FATIA" "$t" "$MODELO" > /dev/null 2>&1) &
  diz "$t começou (saida em .claude/esteira/$id/saida.log)"
  sleep 5 # o git do worktree e o docker não gostam de largada simultânea
done
wait

# --- o quadro ----------------------------------------------------------------------
echo
echo "| task | resultado | rodadas | US\$ |"
echo "|---|---|---|---|"
TOTAL=0; APROVADAS=()
for t in "${TASKS[@]}"; do
  id=$(echo "$FATIA-$t" | tr '[:upper:]' '[:lower:]')
  e=$RAIZ/.claude/esteira/$id/estado.json
  # estado.json mais velho que esta largada é de outra esteira: esta parou antes de começar.
  if [ -f "$e" ] && [[ ! "$(jq -r .desde "$e")" < "$INICIO" ]]; then
    fase=$(jq -r .fase "$e"); det=$(jq -r .detalhe "$e"); gasto=$(jq -r .gasto "$e"); rod=$(jq -r .rodada "$e")
  else
    fase=parou; det="não começou: rode só ela para ver o motivo"; gasto=0; rod=0
  fi
  [ "$fase" = aprovado ] && APROVADAS+=("$t")
  echo "| $t | $fase${det:+ ($det)} | $rod | $gasto |"
  TOTAL=$(awk -v a="$TOTAL" -v b="$gasto" 'BEGIN{printf "%.2f", a+b}')
done
echo
echo "total: US\$ $TOTAL"

# Arquivos tocados por mais de uma task aprovada.
if [ ${#APROVADAS[@]} -gt 1 ]; then
  sobra=$(for t in "${APROVADAS[@]}"; do
    b=esteira/$(echo "$FATIA-$t" | tr '[:upper:]' '[:lower:]')
    git -C "$RAIZ" diff --name-only "$BASE...$b" | sed "s|$| $t|"
  done | sort | awk '{n[$1]++; q[$1]=q[$1]" "$2} END{for(f in n) if(n[f]>1) print "- " f ":" q[f]}')
  if [ -n "$sobra" ]; then
    echo
    echo "Arquivos que mais de uma tocou (levar uma pede conferir a outra contra a main nova):"
    echo "$sobra"
  fi
fi
echo
echo "relatórios: .claude/esteira/<fatia>-<task>/relatorio.md"
