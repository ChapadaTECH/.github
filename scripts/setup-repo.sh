#!/usr/bin/env bash
# Configura um repositório da organização JacobinaTech com o padrão da comunidade.
# Rode UMA vez, logo após criar o repo a partir do template-projeto.
#
#   ./scripts/setup-repo.sh <repo> [--turma <slug-do-time>] [--deploy]
#
#   <repo>            nome do repositório (sem a org), ex.: app-agenda-saude
#   --turma <slug>    time da turma que recebe permissão Write (ex.: turma-2026-1)
#   --deploy          cria os environments "preview" (aprovação do time professores) e "production" (só main)
#
# Requer: gh CLI autenticado com permissão de admin na org (gh auth login).
# O que NÃO faz: secrets (adicione nos environments pela interface — nunca passe chaves por script/terminal).
set -euo pipefail

ORG="JacobinaTech"
REVIEWERS_TEAM="professores"
GITHUB_ACTIONS_APP_ID=15368 # integração "GitHub Actions" — origem dos checks build/branch-name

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
  team_id=$(gh api "orgs/$ORG/teams/$REVIEWERS_TEAM" --jq .id)

  step "Environment 'preview' (aprovação do time $REVIEWERS_TEAM)"
  gh api -X PUT "$R/environments/preview" --input - --silent <<JSON
{ "reviewers": [ { "type": "Team", "id": $team_id } ], "deployment_branch_policy": null }
JSON

  step "Environment 'production' (somente a branch main)"
  gh api -X PUT "$R/environments/production" --input - --silent <<JSON
{ "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true } }
JSON
  gh api "$R/environments/production/deployment-branch-policies" --jq '.branch_policies[].name' | grep -qx main \
    || gh api -X POST "$R/environments/production/deployment-branch-policies" --silent -f name=main -f type=branch
fi

printf '\n✅ %s configurado.\nPendências manuais:\n' "$ORG/$repo"
$deploy && echo "  - Adicione os secrets de deploy nos environments 'preview' e 'production' (Settings → Environments)."
echo "  - Confirme que o template trouxe .github/CODEOWNERS (* @$ORG/$REVIEWERS_TEAM)."
echo "  - Os checks build/branch-name só aparecem na UI do ruleset depois do primeiro push — já estão configurados."
