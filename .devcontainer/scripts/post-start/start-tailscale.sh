#!/usr/bin/env bash
# Starts tailscaled on every container start. Installed by
# post-create/install-tailscale.sh.
#
# Userspace networking: no tun device or extra privileges. Nothing in the
# container gets a tailnet address or routes. The ways in are Tailscale SSH
# (turned on below, so the phone can attach to herdr-core; it can only log in
# as vscode, because tailscaled isn't root) and whatever `tailscale serve`
# publishes, which should be nothing (`tailscale serve status`). Which
# devices may connect is decided by the tailnet policy, not here: see
# "Tailscale" in .devcontainer/AGENTS.md.
# Like start-herdr-core.sh, nothing restarts it if it exits; run this script again.
set -euo pipefail

LIB="$HOME/.local/lib/tailscale"
STATE="$HOME/.local/share/tailscale"
SOCK="$STATE/tailscaled.sock"
PIDFILE="$STATE/tailscaled.pid"
LOG="$STATE/tailscaled.log"
TS="$HOME/.local/bin/tailscale"

if [[ ! -x "$LIB/tailscaled" || ! -x "$TS" ]]; then
  echo "Tailscale isn't installed; skipping (.devcontainer/scripts/post-create/install-tailscale.sh)"
  exit 0
fi

# The state directory holds the node key: whoever copies it is this node.
mkdir -p "$STATE"
chmod 700 "$STATE"

if [[ -s "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null \
  && tr '\0' ' ' <"/proc/$(cat "$PIDFILE")/cmdline" | grep -q 'tailscaled'; then
  echo "tailscaled is already running (pid $(cat "$PIDFILE"))"
else
  rm -f "$SOCK"
  # No --socks5-server or --outbound-http-proxy-listen: without them,
  # programs in the container can't open connections into the tailnet.
  setsid nohup "$LIB/tailscaled" \
    --tun=userspace-networking \
    --statedir="$STATE" \
    --socket="$SOCK" \
    >>"$LOG" 2>&1 </dev/null &
  echo $! >"$PIDFILE"
  echo "tailscaled started (pid $!); log: $LOG"
fi

for _ in $(seq 20); do
  [[ -S "$SOCK" ]] && break
  sleep 0.5
done

# Tailscale SSH gives a shell here, with the bws client, the Proxmox proxy
# and kube credentials. It's a pref, so this only re-asserts it.
if "$TS" set --ssh; then
  echo "Tailscale SSH is on (turn it off: tailscale set --ssh=false)"
else
  echo "Couldn't turn on Tailscale SSH (tailscale set --ssh)" >&2
fi

state="$("$TS" status --json 2>/dev/null | jq -r '.BackendState' || true)"
case "$state" in
  Running)
    echo "Tailscale is connected as $("$TS" status --json | jq -r '.Self.DNSName')"
    ;;
  NeedsLogin|NoState|"")
    cat <<'EOF'
Tailscale isn't logged in yet. Run (see "Tailscale" in .devcontainer/AGENTS.md):
  tailscale up --hostname=homelab-devcontainer --accept-routes=false --accept-dns=false --ssh
EOF
    ;;
  *)
    echo "Tailscale state: $state (tailscale status for details)"
    ;;
esac
