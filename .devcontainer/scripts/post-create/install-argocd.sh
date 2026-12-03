#!/usr/bin/env bash
# Installs the latest argocd CLI.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! argocd version --client &>/dev/null; then
  curl -fsSL "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${ARCH}" \
    -o "$BIN/argocd"
  chmod +x "$BIN/argocd"
fi

completion argocd argocd completion bash
