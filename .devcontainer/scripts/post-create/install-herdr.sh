#!/usr/bin/env bash
# Installs herdr (https://github.com/herdrdev/herdr), the agent multiplexer
# that post-start/start-herdr.sh runs as a background server. Pinned and
# checksum-verified. To update: bump HERDR_VERSION and both digests from
#   gh api repos/herdrdev/herdr/releases/tags/v<version> \
#     --jq '.assets[] | select(.name|test("linux")) | "\(.name) \(.digest)"'
#
# Downloaded straight into ~/.local/bin, not via herdr.dev/install.sh: that
# script stages in /tmp and mv's the binary over (see "SELinux labels" in
# AGENTS.md).
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

HERDR_VERSION="0.9.5"
declare -A HERDR_SHA256=(
  [x86_64]="14d9e8bc8b4a9e0118d77c32266f76d461f09b40342eb23752960bd89f59929d"
  [aarch64]="17d7536f2da50859523680ef279dffcac8e4a235f4e46fe8da6c2ec44141897c"
)
# herdr names its assets by uname -m.
case "$ARCH" in
  amd64) HERDR_ARCH="x86_64" ;;
  arm64) HERDR_ARCH="aarch64" ;;
esac

if ! "$BIN/herdr" -V 2>/dev/null | grep -qw "$HERDR_VERSION"; then
  part="$BIN/.herdr.part"
  trap 'rm -f "$part"' EXIT
  curl -fsSL -o "$part" \
    "https://github.com/herdrdev/herdr/releases/download/v${HERDR_VERSION}/herdr-linux-${HERDR_ARCH}"
  echo "${HERDR_SHA256[$HERDR_ARCH]}  $part" | sha256sum -c --quiet -
  chmod +x "$part"
  mv -f "$part" "$BIN/herdr"
  echo "herdr $HERDR_VERSION installed"
  # A running server keeps the old binary until it's restarted
  # (herdr server stop, then post-start/start-herdr.sh).
fi

# herdr has no telemetry, but it checks herdr.dev in the background for new
# versions and agent-detection manifests. The version is pinned here, so turn
# both off. Written only into a config without an [update] table, so edits
# you make there are kept.
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/herdr/config.toml"
mkdir -p "$(dirname "$CONFIG")"
if ! grep -q '^\[update\]' "$CONFIG" 2>/dev/null; then
  cat >>"$CONFIG" <<'EOF'

# Added by .devcontainer/scripts/post-create/install-herdr.sh: the version
# is pinned there, so don't phone herdr.dev for updates.
[update]
version_check = false
manifest_check = false
EOF
fi

completion herdr herdr completion bash
