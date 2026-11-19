#!/usr/bin/env bash
# A tela da esteira: um quadro com cada task (fase, rodada, gasto), o relatório e o
# log ao vivo, e as lições do projeto. Só lê .claude/esteira/; não manda nada a
# ninguém e só escuta em 127.0.0.1.
#
# uso, da raiz do projeto: painel.sh [porta]    (padrão 4777) → http://127.0.0.1:4777
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(git rev-parse --show-toplevel)
DIR=$RAIZ/.claude/esteira
PORTA=${1:-4777}
LICOES=$RAIZ/.claude/esteira-licoes.md
[ -f "$RAIZ/.claude/esteira.sh" ] && LICOES=$(LICOES=$LICOES; source "$RAIZ/.claude/esteira.sh" >/dev/null 2>&1; echo "$LICOES")
command -v jq >/dev/null || { echo "falta o jq"; exit 1; }

mkdir -p "$DIR"
git -C "$RAIZ" check-ignore -q .claude/esteira/ || echo "/.claude/esteira/" >> "$(git -C "$RAIZ" rev-parse --git-common-dir)/info/exclude"
cp "$AQUI/painel.html" "$DIR/index.html"

gerar() {
  local e id vivo existe cards=()
  for e in "$DIR"/*/estado.json; do
    [ -f "$e" ] || continue
    id=$(basename "$(dirname "$e")")
    vivo=false; kill -0 "$(jq -r .pid "$e")" 2>/dev/null && vivo=true
    existe=false; git -C "$RAIZ" show-ref -q "refs/heads/$(jq -r .branch "$e")" && existe=true
    cards+=("$(jq -c --arg id "$id" --argjson vivo $vivo --argjson existe $existe \
      '. + {id:$id, vivo:$vivo, branch_existe:$existe}' "$e")")
  done
  {
    printf '{"projeto":%s,"agora":"%s","licoes":%s,"cards":[' \
      "$(basename "$RAIZ" | jq -R .)" "$(date -Iseconds)" \
      "$( { [ -f "$LICOES" ] && grep '^- ' "$LICOES" || true; } | jq -Rs .)"
    (IFS=,; printf '%s' "${cards[*]}")
    printf ']}'
  } > "$DIR/painel.json.tmp" && mv "$DIR/painel.json.tmp" "$DIR/painel.json"
}

gerar
python3 -m http.server "$PORTA" --bind 127.0.0.1 --directory "$DIR" >/dev/null 2>&1 &
SERVIDOR=$!
trap 'kill $SERVIDOR 2>/dev/null' EXIT
echo "painel em http://127.0.0.1:$PORTA (Ctrl+C para fechar)"
while kill -0 $SERVIDOR 2>/dev/null; do sleep 2; gerar; done
