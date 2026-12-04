#!/usr/bin/env bash
# Configura um repositório da organização ChapadaTECH com o padrão da comunidade.
# Rode UMA vez, logo após criar o repo a partir do template-projeto.
#
#   ./scripts/setup-repo.sh <repo> [--turma <slug-do-time>] [--deploy]
#
#   <repo>            nome do repositório (sem a org), ex.: app-agenda-saude
#   --turma <slug>    time da turma que recebe permissão Write (ex.: turma-2026-1)
#   --deploy          cria os environments "preview" e "production", ambos restritos à main
#
# Requer: gh CLI autenticado como owner da org, com o escopo admin:org (gh auth refresh -s admin:org).
# O que NÃO faz: secrets (adicione nos environments pela interface — nunca passe chaves por script/terminal).
set -euo pipefail

ORG="ChapadaTECH"
REVIEWERS_TEAM="professores"
GITHUB_ACTIONS_APP_ID=15368 # integração "GitHub Actions" — origem dos checks build/branch-name
BOT_APP_SLUG="chapadatech-bot" # GitHub App que abre os PRs (auto-pr.yml) sem "Approve and run workflows"

repo="${1:-}"; shift || true
turma=""; deploy=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --turma) turma="$2"; shift 2 ;;
    --deploy) deploy=true; shift ;;
    *) echo "Opção desconhecida: $1" >&2; exit 1 ;;
  esac
done
[[ -z "$repo" ]] && { sed -n '2,13p' "$0"; exit 1; }

R="repos/$ORG/$repo"
gh api "$R" --silent || { echo "Repositório $ORG/$repo não encontrado (ou sem acesso)." >&2; exit 1; }
step() { printf '\n▶ %s\n' "$1"; }

step "Configurações gerais (auto-delete de branches, merge por PR)"
gh api -X PATCH "$R" --silent \
  -F delete_branch_on_merge=true \
  -F allow_auto_merge=false

step "Actions: GITHUB_TOKEN read-only por padrão + permitir abrir PRs (auto-pr.yml)"
gh api -X PUT "$R/actions/permissions/workflow" --silent \
  -f default_workflow_permissions=read \
  -F can_approve_pull_request_reviews=true

step "Times: $REVIEWERS_TEAM (maintain)${turma:+ e $turma (push/Write)}"
gh api -X PUT "orgs/$ORG/teams/$REVIEWERS_TEAM/repos/$ORG/$repo" --silent -f permission=maintain
[[ -n "$turma" ]] && gh api -X PUT "orgs/$ORG/teams/$turma/repos/$ORG/$repo" --silent -f permission=push

step "GitHub App $BOT_APP_SLUG: instalação + variável CHAPADATECH_APP_ID e secret CHAPADATECH_APP_PRIVATE_KEY"
repo_id=$(gh api "$R" --jq .id)
gh api -X PUT "orgs/$ORG/actions/variables/CHAPADATECH_APP_ID/repositories/$repo_id" --silent \
  || echo "  ⚠ variável CHAPADATECH_APP_ID não encontrada na org"
gh api -X PUT "orgs/$ORG/actions/secrets/CHAPADATECH_APP_PRIVATE_KEY/repositories/$repo_id" --silent \
  || echo "  ⚠ secret CHAPADATECH_APP_PRIVATE_KEY não encontrado na org"
installation_id=$(gh api "orgs/$ORG/installations" --jq ".installations[] | select(.app_slug==\"$BOT_APP_SLUG\") | .id" || true)
if [[ -n "$installation_id" ]] && gh api -X PUT "user/installations/$installation_id/repositories/$repo_id" --silent 2>/dev/null; then
  echo "  App instalado no repositório"
else
  app_manual=true
  echo "  ⚠ não foi possível instalar o App por aqui (veja as pendências no fim)"
fi

step "Ruleset 'main protegida' (PR + code owners + checks build e branch-name)"
existing=$(gh api "$R/rulesets" --jq '.[] | select(.name=="main protegida") | .id' || true)
ruleset=$(cat <<JSON
{
  "name": "main protegida",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 1,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": true,
        "require_last_push_approval": false,
        "required_review_thread_resolution": true
    } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": false,
        "required_status_checks": [
          { "context": "build", "integration_id": $GITHUB_ACTIONS_APP_ID },
          { "context": "branch-name", "integration_id": $GITHUB_ACTIONS_APP_ID }
        ]
    } }
  ]
}
JSON
)
if [[ -n "$existing" ]]; then
  echo "$ruleset" | gh api -X PUT "$R/rulesets/$existing" --input - --silent && echo "  atualizado (#$existing)"
else
  echo "$ruleset" | gh api -X POST "$R/rulesets" --input - --silent && echo "  criado"
fi

if $deploy; then
  # Os dois environments só aceitam a main: o preview é publicado por um workflow_run (que roda na main),
  # então um workflow editado numa branch nunca alcança o secret. Sem aprovação manual.
  for env in preview production; do
    step "Environment '$env' (somente a branch main)"
    gh api -X PUT "$R/environments/$env" --input - --silent <<JSON
{ "reviewers": [], "wait_timer": 0, "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true } }
JSON
    gh api "$R/environments/$env/deployment-branch-policies" --jq '.branch_policies[].name' | grep -qx main \
      || gh api -X POST "$R/environments/$env/deployment-branch-policies" --silent -f name=main -f type=branch
  done
fi

printf '\n✅ %s configurado.\nPendências manuais:\n' "$ORG/$repo"
$deploy && echo "  - Adicione o secret FIREBASE_SERVICE_ACCOUNT nos environments 'preview' e 'production' (Settings → Environments), nunca em Repository secrets."
$deploy && echo "  - Adicione os workflows 'ChapadaTECH — Firebase Hosting' e '… (preview)' em Actions → New workflow."
${app_manual:-false} && echo "  - Instale o App: github.com/organizations/$ORG/settings/installations → $BOT_APP_SLUG → Configure → adicione $repo."
echo "  - Confirme que o template trouxe .github/CODEOWNERS (* @$ORG/$REVIEWERS_TEAM)."
echo "  - Os checks build/branch-name só aparecem na UI do ruleset depois do primeiro push — já estão configurados."
