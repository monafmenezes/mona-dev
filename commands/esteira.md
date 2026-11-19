---
description: Passa uma task do tasks.md pela esteira — executor em worktree com banco descartável, portões por fora, revisores no diff, volta com motivo até 3 rodadas. Nada vai para a main.
argument-hint: "<fatia> <task> [task...] [modelo]   ex.: 033 T004  ou  033 T006 T007"
---

Rode, a partir da raiz do projeto e **em segundo plano** (leva de 10 a 40 minutos).
Uma task:

```
${CLAUDE_PLUGIN_ROOT}/esteira/esteira.sh $ARGUMENTS
```

Mais de uma task: elas rodam juntas (`PARALELO=3` de cada vez), cada uma no seu worktree
e com o seu banco, todas do HEAD de agora. No fim, um quadro com o resultado de cada uma e
os arquivos que mais de uma tocou:

```
${CLAUDE_PLUGIN_ROOT}/esteira/varias.sh $ARGUMENTS
```

Só junte tasks independentes (marcadas `[P]`, ou que não dependem uma da outra). Levar uma
muda a base das outras: se as duas tocaram o mesmo arquivo, leve uma, confira a outra
contra a main nova e, se precisar, dê mais uma volta nela com `CONTINUAR`.

**A tela:** `${CLAUDE_PLUGIN_ROOT}/esteira/painel.sh` (em segundo plano) serve em
`http://127.0.0.1:4777` o quadro das tasks (executor, portões, revisores, aprovado,
reprovado), com o log ao vivo, o relatório e as lições. Abra no navegador do app.

Para mais uma volta num branch que a esteira já entregou (ela leu o relatório e quer
um conserto), passe o motivo, com a evidência, em `CONTINUAR="..."` antes do comando: o
executor retoma a mesma sessão no mesmo worktree, e portões e revisores rodam de novo.

**Lições:** quando uma execução leva reprovação, um Haiku tira dela no máximo duas regras
que valem para outras tasks e grava em `.claude/esteira-licoes.md` (versionado). Elas entram
no pedido do executor e dos revisores das próximas. O relatório mostra as novas: leia com
ela e apague a que não servir antes de commitar o arquivo.

Se o projeto não tem `.claude/esteira.sh`, não rode: mostre o modelo
`${CLAUDE_PLUGIN_ROOT}/esteira/projeto.exemplo.sh` e monte a configuração com ela
(portões, banco, env falso, revisores).

Quando terminar, leia `.claude/esteira/<fatia>-<task>/relatorio.md` e traga para ela, curto:
resultado, gasto, rodadas, as lições novas, os `[bloqueia]` que voltaram e os `[aviso]` que ficaram, e as
dúvidas de spec do executor. Confira o diff antes de dizer que está bom. Levar para a main
(`git merge --squash` e commit com mensagem de verdade) ou jogar fora é decisão dela.
