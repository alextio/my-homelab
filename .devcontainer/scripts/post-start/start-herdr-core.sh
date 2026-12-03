#!/usr/bin/env bash
# Starts the herdr-core core on every container start. Installed by
# post-create/install-herdr-core.sh. Any hc command starts the core when
# it isn't running, but with no systemd here it then ends with whatever
# started it, such as the phone's SSH session. Starting it here, detached
# with setsid, ties it to nothing. It listens only on a unix socket in
# ~/.local/state/herdr-core/default/ (no TCP port); its log is core.log
# there. Nothing restarts it if it exits; run this script again.
set -euo pipefail

HC="$HOME/.local/bin/herdr-core"

if [[ ! -x "$HC" ]]; then
  echo "herdr-core isn't installed; skipping (.devcontainer/scripts/post-create/install-herdr-core.sh)"
  exit 0
fi

# Terminals opened through the API (the iPhone app) start in the core's
# working directory, so start it in the repo (workspaceFolder in
# devcontainer.json). hc tracks its own core, so there's no pid file:
# `server start` does nothing when the core is already running, even one
# started somewhere else (hc server stop, then run this script again).
cd /workspace
if out="$(setsid "$HC" server start --json </dev/null 2>/dev/null)" \
  && pid="$(jq -er '.pid' <<<"$out")"; then
  echo "herdr-core core is running (pid $pid); attach with: hc"
else
  echo "herdr-core core didn't start: $out (see ~/.local/state/herdr-core/default/core.log)" >&2
  exit 1
fi
