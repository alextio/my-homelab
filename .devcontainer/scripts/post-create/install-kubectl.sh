#!/usr/bin/env bash
# Installs the latest stable kubectl, plus a `k` alias that completes like it.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! kubectl version --client &>/dev/null; then
  KUBECTL_VERSION="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl" \
    -o "$BIN/kubectl"
  chmod +x "$BIN/kubectl"
fi

add_to_bashrc 'alias k=kubectl'

completion kubectl kubectl completion bash
# bash-completion lazy-loads by command name, so `k` needs its own file.
# write_completion, not completion: `k` is an alias, not a command.
write_completion k sh -c 'kubectl completion bash && echo "complete -o default -F __start_kubectl k"'
