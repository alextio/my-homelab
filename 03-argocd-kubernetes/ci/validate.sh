#!/usr/bin/env bash
# Render every Application, validate the result with kubeconform, and check
# the repo rules in AGENTS.md. CI's validate job and the pre-push hook both
# run this, so a push fails locally the way CI would.
#
# Usage: ci/validate.sh [out-dir]   (default: a temp dir)
# Needs helm, and python3 with pyyaml (or uv). Downloads kubeconform into
# ~/.cache if it isn't on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."

KUBECONFORM_VERSION=${KUBECONFORM_VERSION:-v0.7.0}
# k3s on the cluster is v1.36 (02-ansible's k3s_cluster k3s_version)
KUBERNETES_VERSION=${KUBERNETES_VERSION:-1.36.0}

out=${1:-$(mktemp -d)}
py=(python3)
python3 -c 'import yaml' 2>/dev/null || py=(uv run -q --no-project --with pyyaml python3)

if command -v kubeconform >/dev/null; then
  kubeconform=kubeconform
else
  os=$(uname -s | tr '[:upper:]' '[:lower:]')
  case $(uname -m) in x86_64) arch=amd64 ;; aarch64|arm64) arch=arm64 ;; *) arch=$(uname -m) ;; esac
  dir=${XDG_CACHE_HOME:-$HOME/.cache}/kubeconform/$KUBECONFORM_VERSION
  kubeconform=$dir/kubeconform
  if [[ ! -x $kubeconform ]]; then
    mkdir -p "$dir"
    curl -fsSL "https://github.com/yannh/kubeconform/releases/download/$KUBECONFORM_VERSION/kubeconform-$os-$arch.tar.gz" \
      | tar -xz -C "$dir" kubeconform
  fi
fi

echo "rendering Applications into $out" >&2
"${py[@]}" ci/render.py --out "$out" 2>/dev/null
"$kubeconform" -strict -summary -ignore-missing-schemas \
  -kubernetes-version "$KUBERNETES_VERSION" \
  -schema-location default \
  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
  "$out"
"${py[@]}" ci/check_rules.py --rendered "$out"
