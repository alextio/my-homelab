# shellcheck shell=bash
# Shared setup for post-create/install-*.sh. Source it first:
#   source "$(dirname "$0")/../lib/common.sh"
# It lives outside post-create/ so postCreateCommand's glob doesn't run it.
#
# Each install-<tool>.sh installs one tool into the home volume (skipped when
# it's already there) and then regenerates its bash completion, so the
# completion follows tool upgrades. A failed install stops post-create; a
# failed completion is only reported.
set -euo pipefail

# shellcheck disable=SC2034  # ARCH is used by the scripts that source this.
case "$(uname -m)" in
  x86_64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *) echo "Unsupported arch: $(uname -m)" >&2; exit 1 ;;
esac

BIN="$HOME/.local/bin"
COMPLETIONS="${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions"
mkdir -p "$BIN" "$COMPLETIONS"
export PATH="$BIN:$PATH"

# add_to_bashrc <line>: append <line> to ~/.bashrc unless it's already there.
add_to_bashrc() {
  grep -qxF "$1" "$HOME/.bashrc" 2>/dev/null || echo "$1" >>"$HOME/.bashrc"
}
add_to_bashrc 'export PATH="$HOME/.local/bin:$PATH"'

# completion <command> <generator...>: write the generator's output to
# bash-completion's per-user directory, which it lazy-loads by command name on
# the first <Tab> (so it costs nothing at shell startup). The bash-completion
# package is in the Dockerfile; ~/.bashrc (from /etc/skel) already sources it.
completion() {
  if ! command -v "$1" &>/dev/null; then
    echo "completion: $1 not installed, skipped" >&2
    return 0
  fi
  write_completion "$@"
}

# write_completion <name> <generator...>: like completion, without checking
# that <name> is a command (for an alias).
write_completion() {
  local cmd="$1"; shift
  if "$@" >"$COMPLETIONS/$cmd.tmp" 2>/dev/null && [ -s "$COMPLETIONS/$cmd.tmp" ]; then
    mv -f "$COMPLETIONS/$cmd.tmp" "$COMPLETIONS/$cmd"
  else
    rm -f "$COMPLETIONS/$cmd.tmp"
    echo "completion: $cmd failed to generate, skipped" >&2
  fi
}
