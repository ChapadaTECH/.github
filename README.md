# ChapadaTECH/.github

Repositório especial da organização:

| Pasta | Função |
| --- | --- |
| `profile/` | README exibido na página da organização (github.com/ChapadaTECH) |
| `workflow-templates/` | Workflows sugeridos em *Actions → New workflow* de qualquer repo da org |
| `scripts/` | Ferramentas para professores |

## Criar um repositório de projeto

1. **github.com/ChapadaTECH/template-projeto → Use this template → Create a new repository** (owner: ChapadaTECH, público).
2. Configure o repositório (uma vez):

   ```bash
   ./scripts/setup-repo.sh <nome-do-repo> --turma <time-da-turma>          # sem deploy
   ./scripts/setup-repo.sh <nome-do-repo> --turma <time-da-turma> --deploy # com environments preview/production (ambos só da main)
   ```

   Aplica: auto-delete de branches, permissões de Actions, times (`professores` = maintain, turma = write),
   acesso à variável e ao secret do App `chapadatech-bot` (que abre os PRs sem "Approve and run workflows")
   e o ruleset **main protegida** (PR + code owners + checks `build` e `branch-name`).
   A instalação do App no repositório novo é manual: *Organization settings → GitHub Apps → chapadatech-bot → Configure*.
3. Se houver deploy: adicione os dois workflows em *Actions → New workflow*: **ChapadaTECH — Firebase Hosting**
   (build de PR + produção) e **ChapadaTECH — Firebase Hosting (preview)** (publica o preview de cada PR,
   sem aprovação manual e sem rodar código da branch). O secret `FIREBASE_SERVICE_ACCOUNT` vai **só** nos
   environments `preview` e `production`, nunca em *Repository secrets*.

Requer o [GitHub CLI](https://cli.github.com) (`brew install gh`, `gh auth login` e `gh auth refresh -s admin:org`).
