#!/usr/bin/env bash
# Install the Galaxy requirements into .ansible/ and --syntax-check every
# playbook. CI's lint job and the pre-push hook both run this.
#
# Without .vault_pass (CI), a dummy password stands in: encrypted vars just
# stay opaque, which is enough for a syntax check.
set -euo pipefail
# Git sets these for hooks (GIT_DIR in a linked worktree); left set, the
# git clone ansible-galaxy makes for a git-sourced collection checks out
# the version in this repo instead, and fails.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
cd "$(dirname "$0")/.."

export ANSIBLE_ROLES_PATH=${ANSIBLE_ROLES_PATH:-roles:.ansible/roles}
export ANSIBLE_COLLECTIONS_PATH=${ANSIBLE_COLLECTIONS_PATH:-.ansible/collections}
if [[ -z ${ANSIBLE_VAULT_PASSWORD_FILE:-} && ! -f .vault_pass ]]; then
  ANSIBLE_VAULT_PASSWORD_FILE=$(mktemp)
  echo dummy > "$ANSIBLE_VAULT_PASSWORD_FILE"
  export ANSIBLE_VAULT_PASSWORD_FILE
fi

ansible-galaxy role install -r requirements.yml -p .ansible/roles >/dev/null
ansible-galaxy collection install -r requirements.yml -p .ansible/collections >/dev/null

fail=0
for p in playbooks/*/sync.y*ml playbooks/k3s-argocd/secrets.yaml; do
  if ! log=$(ansible-playbook --syntax-check "$p" 2>&1); then
    echo "$p: syntax check failed" >&2
    echo "$log" >&2
    fail=1
  fi
done
exit $fail
