# Roadmap

Improvements we intend to make to the homelab. Format: [AGENTS.md](AGENTS.md).
Finished work moves to [docs/journey/](../journey/).

## Now

- **Rewrite 02-ansible with standard Ansible structure.** One role per
  tool, a shared `release_install` role for pinned, checksum-verified
  downloads, YAML inventory, thin playbooks per host group, run with
  `--limit`/`--tags`, and Molecule tests, built next to the current tree
  in `02-ansible-rewrite/` and switched over host by host.
  Design: [ansible-rewrite.md](ansible-rewrite.md).
- **Performance alerts.** Turn on Alertmanager with a notification
  receiver, then alert on performance spikes (CPU pressure, steal time,
  throttling, disk latency, Traefik p99) on top of the chart's default
  rules, so problems reach the phone instead of waiting in Grafana.
  Design: [performance-alerting.md](performance-alerting.md).
- **Finish coder-1 setup.** Install the homelab CA and the remaining default
  tools (Python with uv, Go, Rust, Chromium with Playwright). T3 Code,
  Node, pi and Claude Code are done.
  from: [coder-1 rootless podman VM](../journey/20261121-coder-1-rootless-podman-vm.md),
  [T3 Code on coder-1](../journey/20261121-t3code-on-coder-1.md)
- **Harden the DuckDNS webhook.** Run it as non-root, build our own image
  without the log line that puts the token in a URL, and give it a dedicated
  namespace and a NetworkPolicy. `TODO(duckdns)` in
  `03-argocd-kubernetes/manifests/templates/duckdns.yaml`.
  from: [Let's Encrypt via DuckDNS](../journey/20261120-lets-encrypt-via-duckdns.md)

## Next

- **Performance tools on the k3s nodes.** An Ansible playbook that
  installs `sysstat`, `linux-tools` (`perf`), `bpfcc-tools` and
  `bpftrace`, so ad hoc profiling (the 60-second checklist, flame graphs,
  `runqlat`, `biolatency`) works on any node without manual setup.
- **Certificate expiry alert.** Alert on
  `certmanager_certificate_expiration_timestamp_seconds`, so a dead webhook
  or a rotated token shows up before every certificate expires on the same
  day. Needs Alertmanager (Performance alerts).
  from: [Let's Encrypt via DuckDNS](../journey/20261120-lets-encrypt-via-duckdns.md)
- **Move Dex off `dex.lan`.** Then remove `homelab-root-ca` from client
  devices. Keep the CA for in-cluster use (bitwarden-sdk-server).
  from: [Let's Encrypt via DuckDNS](../journey/20261120-lets-encrypt-via-duckdns.md)
- **Remove the old `.lan` routes and Dex callbacks** once nothing uses them.
  Do this after the Dex move.
  from: [Let's Encrypt via DuckDNS](../journey/20261120-lets-encrypt-via-duckdns.md)
- **Inbound firewall rules for coder-1.** Decide what may reach it, for
  example SSH and the T3 server (port 3773, where a pairing code is the
  only lock) only from the home subnet and the Tailscale subnet router.
  from: [LAN isolation firewall](../journey/20261121-lan-isolation-firewall-for-coder-1.md),
  [T3 Code on coder-1](../journey/20261121-t3code-on-coder-1.md)

## Later

- **Dev container setup as a playbook.** Replace the post-create install
  scripts with one `devcontainer.yml` that uses the same roles as the
  dev servers, so versions and checksums live in one place. Waits on the
  02-ansible rewrite and its role tests.
  Design: [ansible-rewrite.md](ansible-rewrite.md#later-the-dev-container-runs-a-playbook).
- **Continuous profiling.** Grafana Pyroscope with the Alloy eBPF
  profiler (or Parca), so every pod has flame graphs in Grafana. Its
  agent is a privileged DaemonSet (root on every node): pin the image and
  give it its own namespace, and put the UI behind oauth2-proxy and a
  NetworkPolicy. Waits on Performance alerts and the node tools.
- **Load tests and performance exercises.** Use k6 against a non-critical
  service and watch p99 latency. Practise finding problems: a low CPU
  limit causing throttling, `stress-ng` on the Proxmox host raising steal
  time in the VMs, `fio` on `local-path`. Write each one up in
  `docs/journey/`. Keep runs short: one host also serves the LAN's DNS
  (AdGuard). Waits on Performance alerts.
- **No API tokens on coder-1.** Point Claude Code and pi at agentgateway
  instead. Waits on the agentgateway proxy, which waits on new hardware.
  Design: [agentgateway-for-coder-1.md](agentgateway-for-coder-1.md).
  from: [coder-1 rootless podman VM](../journey/20261121-coder-1-rootless-podman-vm.md)
- **Bring agentgateway back on new hardware.** The proxy crash-loops with
  SIGILL (exit 132), most likely a CPU instruction the current host lacks,
  so nothing serves `192.168.6.202`. On the new host, remove `replicas` from
  `apps/agentgateway/parameters-proxy.yaml` (`03-argocd-kubernetes`).
  from: [Let's Encrypt via DuckDNS](../journey/20261120-lets-encrypt-via-duckdns.md),
  [LAN isolation firewall](../journey/20261121-lan-isolation-firewall-for-coder-1.md)
- **Unpin Claude Code on coder-1.** Remove `claude_code_npm_version`
  (2.1.112, the last release that runs on the Athlon II) from
  `host_vars/coder-1/vars.yml` (`02-ansible`). Waits on new hardware.
  from: [T3 Code on coder-1](../journey/20261121-t3code-on-coder-1.md)
- **Restrict the dev container's tailnet node to the phone.** Tag it
  `tag:devcontainer` and grant only the phone's address on 443, with
  `tests`. Until then any tailnet device can try to pair with its T3
  server. Waits on the Headscale decision; the policy snippet is in
  `.devcontainer/AGENTS.md`.
  from: [T3 Code over Tailscale](../journey/20261121-t3code-over-tailscale-in-devcontainer.md)
- **Replace Tailscale's control plane with Headscale.** Self-hosted, so the
  tailnet policy can live in Git. Not designed yet.
  from: [T3 Code over Tailscale](../journey/20261121-t3code-over-tailscale-in-devcontainer.md)
- **Required CI checks on `main`.** Replace the `paths:` filters in
  `ansible.yml` and `k8s.yml` with a job that detects changes, then require
  `lint`, `vault`, `validate`, `gitleaks` and `pr-title`. Waits on a second
  person opening PRs; until then the pre-push hook is the gate.
  from: [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **If Coder comes back:** a workspace node needs `node-taint` /
  `node-label` in its k3s config, and its old `.node-password.k3s` entry
  deleted. `templates push` needs a Coder owner or template admin.
  from: [Coder workspaces as k3s pods](../journey/20261120-coder-workspaces-as-k3s-pods.md)

## Housekeeping

- **Merge PR #12** (the checks CI runs, on `git push`).
  from: [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **Archive `my-ansible-playbooks` and `my-homelab-k8s`.** Argo CD no
  longer reads either. Add a README pointer to `my-homelab` first.
  from: [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **Port the WIP in `forks/`**, then delete `forks/`, `.git/modules/` and
  the leftover `submodule.*` entries in `.git/config`.
  - 02: the Tailscale playbook and the openshell provider.
  - 03: searxng, vpn, langfuse, the immich PV, the Grafana admin
    ExternalSecret, the homepage namespace move (live: Argo CD prunes and
    recreates), and the `bws-upsert-secret` skill (goes in the root
    `.claude/skills/`).
  from: [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **Check why seven apps are OutOfSync but Healthy** (adguard-home, argocd,
  coder, dex, immich, kube-prometheus-stack, postgres). Mostly HTTPRoutes.
  It's unknown whether this predates the switch to `my-homelab`.
  from: [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **Fix 03's README bootstrap link**, which still points at
  `uth-ansible-playbooks` on Codeberg instead of `02-ansible/`.
  from: [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **Rebuild and verify the dev container** with `devcontainer up`
  (`.devcontainer/AGENTS.md`): check `echo $LOGNAME $LANG` prints
  `vscode C.UTF-8`, that `start-t3.sh` started `t3 serve`, that
  `install-tailscale.sh` and `start-tailscale.sh` ran, and that
  `install-pre-commit.sh` installed the pre-commit, commit-msg and pre-push
  hooks.
  from: [T3 Code on coder-1](../journey/20261121-t3code-on-coder-1.md),
  [T3 Code over Tailscale](../journey/20261121-t3code-over-tailscale-in-devcontainer.md),
  [Submodules to plain directories](../journey/20261203-submodules-to-plain-directories.md)
- **Log the dev container in to Tailscale again before 2027-05-20**, when
  its untagged node key expires (or tag it).
  from: [T3 Code over Tailscale](../journey/20261121-t3code-over-tailscale-in-devcontainer.md)
- **Finish the T3 providers on coder-1.** Enable Pi in the T3 app, log in
  to pi (`/login`) and Claude Code (`claude auth login`), and check T3
  works with Claude Code 2.1.112.
  from: [T3 Code on coder-1](../journey/20261121-t3code-on-coder-1.md)
- **Suspend or delete Coder's `a` account**, if it isn't done yet.
- **Delete the two Bitwarden secrets** for the old coder-1 `coder` user.
  Nothing has read them since PR #5.
- **Check Coder's HTTPRoutes** (`coder` and `coder-lan`), which stay
  OutOfSync in Argo CD, including after Coder was scaled to zero. It's
  unknown whether they were OutOfSync before.
