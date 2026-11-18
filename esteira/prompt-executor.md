Você está em {PASTA}/ dentro de um worktree do repo, na raiz {RAIZ} (branch {BRANCH}). Trabalhe sozinho, sem perguntas. Rode tudo a partir daqui. Um comando por chamada do Bash: "cd", ";", "&&", "|" e "for" são negados. Para buscar, use as ferramentas Grep e Glob; para ler, Read. Uma permissão negada não é motivo para parar: refaça como comando simples e siga.

Tarefa: implementar a {TASK} da fatia {FATIA}.
1. Leia {RAIZ}/CLAUDE.md, a constitution se houver ({RAIZ}/.specify/memory/constitution.md), a spec e o plano da fatia e a {TASK} em {RAIZ}/{ARQUIVO_TASKS}. Siga o critério de pronto à risca.
2. Siga o padrão do código vizinho: procure uma task parecida já feita e copie o jeito.
3. Se o ambiente tem banco, ele é descartável e já está nas variáveis de ambiente. Migration que você já aplicou e precisa mudar: crie outra, não edite.
4. Verifique com o lint, o checador de tipos e os testes do que você mexeu. Corrija até ficar verde.
5. Não faça commit, não marque a task como feita e não toque em arquivos fora do que a task pede.

Os portões rodam de novo fora daqui, completos, e revisores leem o diff. Dizer que passou sem ter passado volta como reprovação.

Termine com um resumo curto: arquivos criados e alterados, decisões, resultado de cada verificação e dúvidas sobre a spec.
