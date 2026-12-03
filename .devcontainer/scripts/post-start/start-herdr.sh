#!/usr/bin/env bash
# Starts the herdr server (`herdr server`) in the background on every
# container start, so agent panes are running before you attach with
# `herdr`. Installed by post-create/install-herdr.sh. The server listens
# only on unix sockets in ~/.config/herdr (no TCP port); its log is
# ~/.config/herdr/herdr-server.log. There's no systemd here, so nothing
# restarts it if it exits; run this script again, or just run `herdr`,
# which starts the server when it isn't running.
set -euo pipefail

HERDR="$HOME/.local/bin/herdr"

if [[ ! -x "$HERDR" ]]; then
  echo "herdr isn't installed; skipping (.devcontainer/scripts/post-create/install-herdr.sh)"
  exit 0
fi

# herdr tracks its own server, so ask it rather than keep a pid file.
if "$HERDR" status server 2>/dev/null | grep -qx 'status: running'; then
  echo "herdr server is already running"
  exit 0
fi

# Panes open in $HOME. The server ignores SIGHUP; setsid + nohup also
# detach it from the postStartCommand exec session. Its output only says
# where the sockets and log are, so it's discarded.
cd "$HOME"
setsid nohup "$HERDR" server >/dev/null 2>&1 </dev/null &

for _ in $(seq 20); do
  if "$HERDR" status server 2>/dev/null | grep -qx 'status: running'; then
    echo "herdr server started (pid $!); attach with: herdr"
    exit 0
  fi
  sleep 0.5
done
echo "herdr server didn't come up; see ~/.config/herdr/herdr-server.log" >&2
exit 1
