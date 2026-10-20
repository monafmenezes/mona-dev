---
description: Retomar o projeto de onde parou, sem reler o repositório
allowed-tools: Bash(git status:*), Bash(git log:*), Bash(cat:*), Bash(grep:*), Bash(awk:*), Bash(date:*)
---

## Checkpoint gravado
!`cat .claude/checkpoint.md 2>/dev/null || echo "(nenhum checkpoint neste projeto)"`

## Estado do git
!`git status --short 2>/dev/null | head -20 || echo "(não é repositório git)"`

## Últimos commits
!`git log --oneline -5 2>/dev/null || true`

## Commits depois do checkpoint
!`git log --oneline --since="@$(date -r .claude/checkpoint.md +%s 2>/dev/null || echo 0)" 2>/dev/null | head -10 || true`

## Ideias
Não triadas (capturadas com `ideia:`):
!`grep -c '^- \[ \]' .claude/ideias.md 2>/dev/null || true`
Em aberto no backlog (já triadas, escritas à mão em "## Ideias em aberto"):
!`awk '/^## /{p=($0 ~ /Ideias em aberto/)} p && /^- / && !/^- \[ \]/' .claude/ideias.md 2>/dev/null | wc -l`

---

Devolva a retomada em **no máximo 15 linhas**, nesta ordem:

1. Uma frase dizendo onde ela parou.
2. O que está sem commit, agrupado por assunto — não listar arquivo por arquivo.
3. O **próximo passo**, já acionável. Antes, compare com **Commits depois do checkpoint**:
   se algum commit já fez o próximo passo, diga que ele parece feito (cite o commit) e
   não o apresente como pendente. Checkpoint é foto do momento em que foi gravado —
   o que veio depois manda.
4. Se houver decisão aguardando ela, diga qual — isso não pode se perder entre sessões.
5. Ideias, uma linha só, com as duas contagens: quantas não triadas (`/ideias` faz a triagem)
   e quantas em aberto no backlog. Nunca diga "nenhuma ideia" se o backlog tiver alguma.

**Não chame nenhuma ferramenta.** Tudo que você precisa já está acima. Reler o
repositório "pra se situar" é exatamente o gasto que este comando existe pra evitar —
se faltar informação, diga o que falta em vez de ir buscar.

Se não havia checkpoint, diga isso em uma linha e ofereça rodar `/checkpoint` ao fim
desta sessão. Não invente o que ela estava fazendo.
