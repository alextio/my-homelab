#!/usr/bin/env bash
# Installs the latest k9s.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! k9s version &>/dev/null; then
  curl -fsSL "https://github.com/derailed/k9s/releases/latest/download/k9s_Linux_${ARCH}.tar.gz" \
    | tar -xz -C "$BIN" k9s
  chmod +x "$BIN/k9s"
fi

completion k9s k9s completion bash
