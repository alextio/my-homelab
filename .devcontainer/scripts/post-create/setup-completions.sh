#!/usr/bin/env bash
# Generates bash completion scripts for the tools install-tools.sh and
# install-tailscale.sh put in the home volume. They go in bash-completion's
# per-user directory, which it lazy-loads by command name on first <Tab>,
# so they cost nothing at shell startup. The bash-completion package itself
# is in the Dockerfile; ~/.bashrc (from /etc/skel) already sources it.
# gh and git ship their own completions under /usr/share.
#
# Regenerated on every post-create so they follow tool upgrades. Runs after
# install-*.sh (glob order). A tool that's missing or fails is skipped.
set -uo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
DIR="${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion/completions"
mkdir -p "$DIR"

# gen <command> <generator...>: write the generator's output to $DIR/<command>.
gen() {
  local cmd="$1"; shift
  if ! command -v "$cmd" &>/dev/null; then
    echo "completion: $cmd not installed, skipped" >&2
    return
  fi
  if "$@" >"$DIR/$cmd.tmp" 2>/dev/null && [ -s "$DIR/$cmd.tmp" ]; then
    mv -f "$DIR/$cmd.tmp" "$DIR/$cmd"
  else
    rm -f "$DIR/$cmd.tmp"
    echo "completion: $cmd failed to generate, skipped" >&2
  fi
}

gen kubectl   kubectl completion bash
gen helm      helm completion bash
gen argocd    argocd completion bash
gen k9s       k9s completion bash
gen kind      kind completion bash
gen tailscale tailscale completion bash
gen coder     coder completion --shell bash --print
gen fj        fj completion bash
gen uv        uv generate-shell-completion bash
gen uvx       uvx --generate-shell-completion bash
# tofu completes itself via `complete -C` (what `tofu -install-autocomplete`
# would append to ~/.bashrc).
gen tofu      printf 'complete -C %q tofu\n' "$(command -v tofu)"

# Ansible's CLIs use argcomplete, installed into their uv tool venv.
REGISTER="$HOME/.local/share/uv/tools/ansible-core/bin/register-python-argcomplete"
if [ -x "$REGISTER" ]; then
  for cmd in ansible ansible-config ansible-console ansible-doc ansible-galaxy \
             ansible-inventory ansible-playbook ansible-pull ansible-vault; do
    gen "$cmd" "$REGISTER" "$cmd"
  done
else
  echo "completion: argcomplete not in the ansible-core venv, ansible skipped" >&2
fi

exit 0
