#!/usr/bin/env bash
# Installs Helm.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! helm version &>/dev/null; then
  HELM_VERSION="${HELM_VERSION:-3.19.0}"
  curl -fsSL "https://get.helm.sh/helm-v${HELM_VERSION}-linux-${ARCH}.tar.gz" \
    | tar -xz -C "$BIN" --strip-components=1 "linux-${ARCH}/helm"
  chmod +x "$BIN/helm"
fi

completion helm helm completion bash
