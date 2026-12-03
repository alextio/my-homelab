#!/usr/bin/env bash
# Installs pre-commit as a uv tool, then its git hooks in this repo.
# default_install_hook_types in .pre-commit-config.yaml decides which hooks
# (pre-commit, commit-msg, pre-push), so the checks run without anyone having to remember
# `pre-commit install`.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

bash "$(dirname "$0")/install-uv.sh"

if ! pre-commit --version &>/dev/null; then
  uv tool install --force pre-commit
fi

root="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
(cd "$root" && pre-commit install)
