#!/usr/bin/env bash
# Fail if any vault.yml in this project is committed in plain text.
# Works from any folder. Git hooks set GIT_DIR, which makes git treat the
# current folder as the repo root, so drop it (GIT_INDEX_FILE stays, so a
# pre-commit run still checks what is staged).
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE
cd "$(dirname "$0")/.."
fail=0
while IFS= read -r f; do
  if ! head -n1 "$f" | grep -q '^\$ANSIBLE_VAULT;'; then
    echo "::error file=$f::$f is not encrypted with ansible-vault"
    fail=1
  fi
done < <(git ls-files -- '*vault.yml' '*vault.yaml')
exit $fail
