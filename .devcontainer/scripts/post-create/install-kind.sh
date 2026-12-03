#!/usr/bin/env bash
# Installs kind, checksum-verified.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! kind version &>/dev/null; then
  KIND_VERSION="${KIND_VERSION:-0.32.0}"
  KIND_URL="https://github.com/kubernetes-sigs/kind/releases/download/v${KIND_VERSION}/kind-linux-${ARCH}"
  KIND_SHA256="$(curl -fsSL "${KIND_URL}.sha256sum" | cut -d' ' -f1)"
  curl -fsSL "$KIND_URL" -o "$BIN/kind"
  echo "${KIND_SHA256}  $BIN/kind" | sha256sum -c - \
    || { rm -f "$BIN/kind"; exit 1; }
  chmod +x "$BIN/kind"
fi

completion kind kind completion bash
