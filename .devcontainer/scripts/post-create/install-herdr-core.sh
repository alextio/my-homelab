#!/usr/bin/env bash
# Installs herdr-core (hc, https://herdr.dev), which keeps terminals and
# coding agents running and which the herdr iPhone app attaches to over
# SSH (it runs ~/.local/bin/herdr-core). post-start/start-herdr-core.sh
# starts its core. Pinned and checksum-verified. To update: bump
# HC_VERSION and both digests from
#   curl -fsSL https://releases.herdr.dev/core/<version>/manifest.json
#
# Not via releases.herdr.dev/core/install.sh: it always takes the latest
# release, and its checksum comes from the same server as the download.
# The digests here are pinned in Git. The tarball is unpacked inside
# ~/.local/bin, not /tmp (see "SELinux labels" in AGENTS.md).
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

HC_VERSION="0.1.23"
declare -A HC_SHA256=(
  [x86_64]="c2779a183d8dae5183e08a3492b7fcb24e95d5da26386428365a884a9c02066d"
  [aarch64]="7ea2d4a3ed1d5b8b93331f72666aabf6e219dc73c1791a84ab4ff4a6ef93483d"
)
# herdr-core names its assets by uname -m.
case "$ARCH" in
  amd64) HC_ARCH="x86_64" ;;
  arm64) HC_ARCH="aarch64" ;;
esac

if ! "$BIN/herdr-core" --version 2>/dev/null | grep -qx "hc $HC_VERSION"; then
  stage="$BIN/.herdr-core.part"
  trap 'rm -rf "$stage"' EXIT
  rm -rf "$stage" && mkdir -p "$stage"
  curl -fsSL -o "$stage/hc.tar.gz" \
    "https://releases.herdr.dev/core/${HC_VERSION}/herdr-core-linux-${HC_ARCH}.tar.gz"
  echo "${HC_SHA256[$HC_ARCH]}  $stage/hc.tar.gz" | sha256sum -c --quiet -
  tar -xzf "$stage/hc.tar.gz" -C "$stage" herdr-core
  chmod 755 "$stage/herdr-core"
  mv -f "$stage/herdr-core" "$BIN/herdr-core"
  echo "herdr-core $HC_VERSION installed"
  # A running core keeps the old binary until it's restarted
  # (hc server restart; its terminals keep running).
fi

# The short name, as upstream's installer adds it. Skipped if something
# else is already called hc.
if ! command -v hc &>/dev/null && [[ ! -e "$BIN/hc" ]]; then
  ln -s herdr-core "$BIN/hc"
fi
# hc has no completion command.
