---
description: Passa uma task do tasks.md pela esteira — executor em worktree com banco descartável, portões por fora, revisores no diff, volta com motivo até 3 rodadas. Nada vai para a main.
argument-hint: "<fatia> <task> [modelo]   ex.: 033 T004"
---

Rode, a partir da raiz do projeto e **em segundo plano** (leva de 10 a 40 minutos):

```
${CLAUDE_PLUGIN_ROOT}/esteira/esteira.sh $ARGUMENTS
```

Para mais uma volta num branch que a esteira já entregou (ela leu o relatório e quer
um conserto), passe o motivo, com a evidência, em `CONTINUAR="..."` antes do comando: o
executor retoma a mesma sessão no mesmo worktree, e portões e revisores rodam de novo.

Se o projeto não tem `.claude/esteira.sh`, não rode: mostre o modelo
`${CLAUDE_PLUGIN_ROOT}/esteira/projeto.exemplo.sh` e monte a configuração com ela
(portões, banco, env falso, revisores).

Quando terminar, leia `.claude/esteira/<fatia>-<task>/relatorio.md` e traga para ela, curto:
resultado, gasto, rodadas, os `[bloqueia]` que voltaram e os `[aviso]` que ficaram, e as
dúvidas de spec do executor. Confira o diff antes de dizer que está bom. Levar para a main
(`git merge --squash` e commit com mensagem de verdade) ou jogar fora é decisão dela.
