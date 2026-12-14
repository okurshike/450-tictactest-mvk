#!/bin/sh
# Gate G4 (Testkonzept, Kapitel 9) before every deployment to prod: promotion, re-deploy and rollback.
# Runs before the approval, so a release that fails here cannot be approved at all.
# Needs: gh (GH_TOKEN, GH_REPO), VERSION, STAGING_VERSION_URL, STAGING_FRONTEND_URL, PROD_VERSION_URL, PROD_FRONTEND_URL
set -eu
fail() { echo "::error::$1"; exit 1; }
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}

# G4.2: accepted on staging (no longer a pre-release) and not rejected. Also for rollbacks (Kapitel 11).
release=$(gh release view "v$VERSION" --json name,isPrerelease --jq '"\(.isPrerelease) \(.name)"')
case "$release" in
  *ABGELEHNT*) fail "v$VERSION was rejected in the Abnahme and never goes to prod" ;;
  true\ *) fail "v$VERSION is still a pre-release, i.e. not accepted on staging yet (Testkonzept 10.3)" ;;
esac

# Version of an environment = the newer of backend and frontend (a release may change only one part)
newest() { printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1; }
running() {
  b=$(curl -fsS --max-time 5 "$1" || echo 0)
  f=$(curl -fsS --max-time 5 "$2/version.txt" || echo 0)
  newest "$b" "$f"
}
prod=$(running "$PROD_VERSION_URL" "$PROD_FRONTEND_URL")
release_url="https://github.com/$GH_REPO/releases/tag/v$VERSION"

if [ "$prod" != 0 ] && [ "$(newest "$VERSION" "$prod")" = "$prod" ]; then
  # Rollback or re-deploy: the target is not newer than prod. Abnahme and staging check do not apply.
  printf '### Rollback/Re-Deploy prod %s → v%s\n\n- Release: %s (angenommen)\n' "$prod" "$VERSION" "$release_url" >> "$summary"
  exit 0
fi

# G4.1: staging runs exactly this version, and its last deployment (with smoke tests and
# environment checks) succeeded
staging=$(running "$STAGING_VERSION_URL" "$STAGING_FRONTEND_URL")
[ "$staging" = "$VERSION" ] || fail "staging runs $staging, not $VERSION: promote only what was tested on staging"
id=$(gh api "repos/$GH_REPO/deployments?environment=staging&per_page=1" --jq '.[0].id')
state=$(gh api "repos/$GH_REPO/deployments/$id/statuses?per_page=1" --jq '.[0].state')
[ "$state" = success ] || fail "last deployment to staging is '$state': smoke tests or environment checks failed"

# G4.3: the approver must find the Abnahme protocol
protocol="docs/abnahme/v$VERSION.md"
gh api "repos/$GH_REPO/contents/$protocol" --silent 2> /dev/null || fail "no Abnahme protocol $protocol on main"

printf '### Promotion v%s nach prod\n\n- prod läuft: %s, staging: %s (letztes Deployment: %s)\n- Release: %s\n- Abnahmeprotokoll: https://github.com/%s/blob/main/%s\n' \
  "$VERSION" "$prod" "$staging" "$state" "$release_url" "$GH_REPO" "$protocol" >> "$summary"
