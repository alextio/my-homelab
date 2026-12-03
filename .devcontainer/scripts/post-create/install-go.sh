#!/usr/bin/env bash
# Installs Go into ~/.local/lib/go, pinned and checksum-verified, linked into
# ~/.local/bin. To update: bump GO_VERSION and both checksums from
# https://go.dev/dl/?mode=json (the linux .tar.gz "archive" entries).
#
# Go ships no bash completion, so `go` completes through gocomplete
# (github.com/posener/complete), pinned; `go install` verifies it against
# the Go checksum database.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

GO_VERSION="1.27.4"
declare -A GO_SHA256=(
  [amd64]="7226736c2339719cda28fbf3a54d71aa63bcefe376e98cef00034268dab24840"
  [arm64]="3392582988a273a87ab5043ee1b2c9c17a2c3c00580bf9326c47a2e0aaaeac92"
)
GOCOMPLETE_VERSION="v2.1.0"

GOROOT_DIR="$HOME/.local/lib/go"
if ! "$GOROOT_DIR/bin/go" version 2>/dev/null | grep -q "^go version go${GO_VERSION} "; then
  tgz="$(mktemp)"
  trap 'rm -f "$tgz"' EXIT
  curl -fsSL -o "$tgz" "https://go.dev/dl/go${GO_VERSION}.linux-${ARCH}.tar.gz"
  echo "${GO_SHA256[$ARCH]}  $tgz" | sha256sum -c --quiet -
  # Go's own advice: never extract over an older Go. Extract straight into
  # the home volume (see "SELinux labels" in AGENTS.md).
  rm -rf "$GOROOT_DIR"
  mkdir -p "$GOROOT_DIR"
  tar -xzf "$tgz" -C "$GOROOT_DIR" --strip-components=1
  echo "Go $GO_VERSION installed"
fi
# go finds its GOROOT through the symlink, so no GOROOT variable is needed.
ln -sfn ../lib/go/bin/go "$BIN/go"
ln -sfn ../lib/go/bin/gofmt "$BIN/gofmt"

# Tools installed later with `go install` land in ~/go/bin.
add_to_bashrc 'export PATH="$PATH:$HOME/go/bin"'

# GOTMPDIR in the home volume, so the binary isn't built in /tmp and moved
# over with /tmp's SELinux label.
if ! go version -m "$BIN/gocomplete" 2>/dev/null \
  | grep -qE "^\s+mod\s+github.com/posener/complete/v2\s+${GOCOMPLETE_VERSION}\s"; then
  mkdir -p "$HOME/.cache/go-tmp"
  GOBIN="$BIN" GOTMPDIR="$HOME/.cache/go-tmp" \
    go install "github.com/posener/complete/v2/gocomplete@${GOCOMPLETE_VERSION}"
fi

completion go printf 'complete -C %q go\n' "$BIN/gocomplete"
