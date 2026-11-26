# JacobinaTech/.github

Repositório especial da organização:

| Pasta | Função |
| --- | --- |
| `profile/` | README exibido na página da organização (github.com/JacobinaTech) |
| `workflow-templates/` | Workflows sugeridos em *Actions → New workflow* de qualquer repo da org |
| `scripts/` | Ferramentas para professores |

## Criar um repositório de projeto

1. **github.com/JacobinaTech/template-projeto → Use this template → Create a new repository** (owner: JacobinaTech, público).
2. Configure o repositório (uma vez):

   ```bash
   ./scripts/setup-repo.sh <nome-do-repo> --turma <time-da-turma>          # sem deploy
   ./scripts/setup-repo.sh <nome-do-repo> --turma <time-da-turma> --deploy # com environments preview/production
   ```

   Aplica: auto-delete de branches, permissões de Actions, times (`professores` = maintain, turma = write)
   e o ruleset **main protegida** (PR + code owners + checks `build` e `branch-name`).
3. Se houver deploy: adicione o workflow em *Actions → New workflow → Jacobina.Tech — Firebase Hosting*
   e o secret `FIREBASE_SERVICE_ACCOUNT` nos environments `preview` e `production`.

Requer o [GitHub CLI](https://cli.github.com) (`brew install gh` e `gh auth login`).
