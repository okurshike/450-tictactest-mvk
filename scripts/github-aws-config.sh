#!/bin/sh
# Copies the current Learner Lab credentials and the tofu outputs to GitHub.
#   sh scripts/github-aws-config.sh                  # credentials only (after every Learner Lab start)
#   sh scripts/github-aws-config.sh staging [prod]   # also the outputs of these environments (after tofu apply)
# Run in the repository root. Needs: gh (logged in), aws (credentials in ~/.aws/credentials), tofu.
set -eu

# Repository secrets: the same for both environments (one Learner Lab account). Never printed, read from stdin.
for key in aws_access_key_id aws_secret_access_key aws_session_token; do
  name=$(echo "$key" | tr 'a-z' 'A-Z')
  aws configure get "$key" | gh secret set "$name"
done
gh variable set AWS_REGION --body "$(aws configure get region || echo us-east-1)"

# Environment variables: same names in every environment, values from that environment's state
for env in "$@"; do
  case "$env" in staging|prod) ;; *) echo "unknown environment: $env" >&2; exit 1 ;; esac
  # create only if missing: a PUT without body would reset the protection rules of prod
  gh api --silent "repos/{owner}/{repo}/environments/$env" 2> /dev/null \
    || gh api --silent --method PUT "repos/{owner}/{repo}/environments/$env"
  for output in instance_id frontend_bucket version_url frontend_url console_url; do
    name=$(echo "$output" | tr 'a-z' 'A-Z')
    gh variable set "$name" --env "$env" --body "$(tofu -chdir="infra/envs/$env" output -raw "$output")"
  done
  # The prod gate (deploy.yml, job without environment) compares the versions of both environments
  prefix=$(echo "$env" | tr "a-z" "A-Z")
  for output in version_url frontend_url; do
    name=$(echo "$output" | tr "a-z" "A-Z")
    gh variable set "${prefix}_$name" --body "$(tofu -chdir="infra/envs/$env" output -raw "$output")"
  done
  echo "Environment $env:"
  gh variable list --env "$env"
done

echo "GitHub secrets and variables updated."
