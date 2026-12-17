#!/usr/bin/env bash
# Print every host and group name in the inventory, one per line. The
# root mise.toml completes --limit and --hosts values with it.
#
# --graph reads no variables, so it needs no vault password, but Ansible
# stops if the configured password file is missing. Without .vault_pass
# (a fresh clone or worktree), a dummy one stands in, as in
# syntax-check.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z ${ANSIBLE_VAULT_PASSWORD_FILE:-} && ! -f .vault_pass ]]; then
  ANSIBLE_VAULT_PASSWORD_FILE=$(mktemp)
  trap 'rm -f "$ANSIBLE_VAULT_PASSWORD_FILE"' EXIT
  echo dummy > "$ANSIBLE_VAULT_PASSWORD_FILE"
  export ANSIBLE_VAULT_PASSWORD_FILE
fi

ansible-inventory --graph 2>/dev/null | sed 's/^[ |]*--//; s/^@//; s/:$//' | sort -u
