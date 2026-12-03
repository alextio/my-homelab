#!/usr/bin/env bash
# Installs forgejo-cli (`fj`) with cargo-binstall, installing that first.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

add_to_bashrc 'export PATH="$HOME/.cargo/bin:$PATH"'
export PATH="$HOME/.cargo/bin:$PATH"

# Neither accepts --version, so check by name.
if ! command -v cargo-binstall &>/dev/null; then
  curl -L --proto '=https' --tlsv1.2 -sSf https://raw.githubusercontent.com/cargo-bins/cargo-binstall/main/install-from-binstall-release.sh | bash
fi

if ! command -v fj &>/dev/null; then
  cargo-binstall forgejo-cli
fi

completion fj fj completion bash
