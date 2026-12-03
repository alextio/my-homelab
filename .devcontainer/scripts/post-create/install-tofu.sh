#!/usr/bin/env bash
# Installs OpenTofu. Completes itself via `complete -C` (what
# `tofu -install-autocomplete` would append to ~/.bashrc).
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! tofu --version &>/dev/null; then
  TOFU_VERSION="${TOFU_VERSION:-1.12.1}"
  curl -fsSL "https://github.com/opentofu/opentofu/releases/download/v${TOFU_VERSION}/tofu_${TOFU_VERSION}_linux_${ARCH}.tar.gz" \
    | tar -xz -C "$BIN" tofu
  chmod +x "$BIN/tofu"
fi

completion tofu printf 'complete -C %q tofu\n' "$BIN/tofu"
