# Configuração da esteira deste projeto. Copie para .claude/esteira.sh e ajuste.
# O motor (esteira.sh do mona-dev) carrega este arquivo; tudo aqui é bash.

# Onde o executor trabalha, relativo à raiz do worktree ("." se for a raiz).
PASTA_DE_TRABALHO=.

# Arquivos ignorados pelo git que o worktree precisa: link (dependências) ou cópia
# (o que o executor pode regenerar, como um cliente gerado).
LINKAR=(node_modules)
COPIAR=()

# Postgres descartável por task; cada rodada de portão ganha um banco novo, para
# provar as migrations do zero. Vazio: o projeto não usa banco.
IMAGEM_DO_BANCO=postgres:17-alpine

# O env de teste a partir da URL do banco. Coloque aqui também as variáveis
# obrigatórias com valor falso: o worktree não tem .env.
ambiente_de_teste() {
  export DATABASE_URL="$1"
}

# Roda num banco vazio antes dos portões (ex.: aplicar as migrations).
preparar_banco() {
  npx prisma migrate deploy
}

# "nome|comando", na ordem; o primeiro que falha reprova a rodada.
PORTOES=(
  "lint|npm run lint"
  "testes|npm test"
)

# Arquivos de teste que já eram instáveis: falha só neles não reprova.
INSTAVEIS=()

# Revisores: os genéricos do plugin, ou agents do projeto (.claude/agents) pelo nome.
REVISORES=(mona-dev:revisor-compliance mona-dev:revisor-migration mona-dev:revisor-performance)

# O que o executor precisa saber deste projeto (comandos exatos, armadilhas).
NOTAS_DO_EXECUTOR=""

# Dado "033", devolve o caminho do tasks.md relativo à raiz.
arquivo_de_tasks() { ls -d specs/"$1"-*/tasks.md | head -1; }

# Opcional: LICOES (padrão .claude/esteira-licoes.md), PROMPT_EXECUTOR, PERMISSOES_EXECUTOR e PERMISSOES_REVISOR trocam os do plugin.
