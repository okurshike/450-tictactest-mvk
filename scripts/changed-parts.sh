#!/bin/sh
# Which parts differ between the version running in an environment and the one to deploy?
# Usage: scripts/changed-parts.sh <running-version> <target-version>   (e.g. 1.7.0 1.9.0)
#   → prints backend=true|false and frontend=true|false
# Compared with what runs in the environment, not with the previous tag: staging and prod can be
# several releases apart (rejected release, hotfix, rollback), and the target gets everything in between.
# Works in both directions, so a rollback to an older version is detected the same way.
set -eu
running=$1
target=$2

if ! git rev-parse -q --verify "refs/tags/v$running" > /dev/null; then
  # Nothing known running (new environment, unreachable, unknown version): deploy everything
  echo "running=$running (no tag), deploying everything" >&2
  echo "backend=true"
  echo "frontend=true"
  exit 0
fi

files=$(git diff --name-only "v$running" "v$target")

# Backend = everything that ends up in the jar. build.gradle counts, but not the
# version line: it changes in every release and would make every release a backend release.
backend=false
if echo "$files" | grep -qE '^(src/main/|settings\.gradle$|gradle/|gradlew)'; then
  backend=true
elif git diff "v$running" "v$target" -- build.gradle | grep -E '^[+-][^+-]' | grep -qvE "^[+-]version = "; then
  backend=true
fi

frontend=false
if echo "$files" | grep -q '^frontend/'; then
  frontend=true
fi

# Everything else (tests, docs, infra/, .github/, .devcontainer/) changes neither the jar nor the frontend
echo "backend=$backend"
echo "frontend=$frontend"
