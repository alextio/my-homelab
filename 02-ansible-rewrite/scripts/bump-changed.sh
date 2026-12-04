#!/usr/bin/env bash
# Usage: scripts/bump-changed.sh <base-ref>
# For every <prefix>_version line changed since <base-ref> in a role's
# defaults/main.yml that has a <prefix>_sha256 block, fills in the
# checksums with bump-release.sh. CI runs this on Renovate's PRs.
set -euo pipefail
cd "$(dirname "$0")/.."
base=$1

git diff --relative --name-only "$base"...HEAD -- 'roles/*/defaults/main.yml' | while read -r f; do
  role=${f#roles/}; role=${role%%/*}
  git diff --relative -U0 "$base"...HEAD -- "$f" \
    | sed -nE 's/^\+([a-z0-9_]+)_version: .*/\1/p' \
    | while read -r prefix; do
        if grep -q "^${prefix}_sha256:" "$f"; then
          echo "== $role ($prefix)" >&2
          scripts/bump-release.sh "$role" "" "$prefix"
        fi
      done
done
