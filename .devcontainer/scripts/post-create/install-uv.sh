#!/usr/bin/env bash
# Installs uv. install-python.sh and install-ansible.sh run this first, since
# they sort before it.
#
# Extracted straight into ~/.local/bin, not via astral's install.sh: that
# script unpacks in the container's /tmp and mv's the binaries over, which
# keeps /tmp's per-container SELinux label, so the next (recreated) container
# can't run, replace or delete them ("Permission denied").
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! uv --version &>/dev/null; then
  UV_VERSION="${UV_VERSION:-0.13.9}"
  UV_TARBALL="uv-$(uname -m)-unknown-linux-gnu.tar.gz"
  UV_URL="https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/${UV_TARBALL}"
  mkdir -p "$HOME/.cache"
  UV_SHA256="$(curl -fsSL "${UV_URL}.sha256" | cut -d' ' -f1)"
  curl -fsSL "$UV_URL" -o "$HOME/.cache/${UV_TARBALL}"
  echo "${UV_SHA256}  $HOME/.cache/${UV_TARBALL}" | sha256sum -c -
  tar -xzf "$HOME/.cache/${UV_TARBALL}" -C "$BIN" --strip-components=1 \
    || { echo "uv: cannot write ~/.local/bin/uv; if it has a stale SELinux label (ls -Z), delete it from the host" >&2; exit 1; }
  rm -f "$HOME/.cache/${UV_TARBALL}"
fi

completion uv  uv generate-shell-completion bash
completion uvx uvx --generate-shell-completion bash
