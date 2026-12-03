#!/usr/bin/env bash
# Installs pre-commit as a uv tool, then its git hooks in this repo and each
# submodule that has a .pre-commit-config.yaml. Each config's
# default_install_hook_types decides which hooks (pre-commit, commit-msg,
# pre-push), so the checks run without anyone having to remember
# `pre-commit install`.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

bash "$(dirname "$0")/install-uv.sh"

if ! pre-commit --version &>/dev/null; then
  uv tool install --force pre-commit
fi

root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
for repo in "$root" "$root/02-ansible" "$root/03-argocd-kubernetes"; do
  # A submodule that isn't checked out yet has no config; skip it.
  if [[ -f "$repo/.pre-commit-config.yaml" ]]; then
    (cd "$repo" && pre-commit install)
  fi
done
