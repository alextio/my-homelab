# 02-ansible-rewrite

Configures the homelab's machines: the Mac, the dev servers, the k3s cluster
and DNS. The design is in
[docs/plan/ansible-rewrite.md](../docs/plan/ansible-rewrite.md); the rules
for changing it are in [CLAUDE.md](CLAUDE.md).

## Run it

```bash
just bootstrap-ansible               # ansible-core via uv, on a fresh machine
just deps                            # Galaxy roles and collections, once
just hosts                           # the inventory as a tree
just check dev_servers coder-1       # dry run with diff
just run dev_servers coder-1 pnpm    # apply one role (its tag) to one host
just run workstations                # on the Mac, for the Mac
just install-check just,pnpm         # dry run of roles on this machine
just install just,pnpm               # apply roles (folder names) here
just install just --hosts coder-1,hp # the same roles on other hosts
```

Each recipe is a plain `ansible-playbook playbooks/<playbook>.yml --limit
<host> --tags <tags>`, so the raw command works too.

## Playbooks

| Playbook | Hosts | What it does |
|---|---|---|
| `workstations.yml` | the Mac | Shell, git, SSH and VS Code config, macOS settings, and the CLI tools |
| `dev_servers.yml` | coder-1, hp, homelab-devcontainer | Shell, git, language toolchains, kubectl, OpenTofu, coding agents and T3 Code (service per host) |
| `podman_docker.yml` | coder-1, hp | Rootless Podman as a Docker drop-in (sudo) |
| `k3s_cluster.yml` | k3s servers and agents | k3s, the Bitwarden token Secret, Argo CD on a fresh cluster (sudo) |
| `dns.yml` | adguard-1 | AdGuard Home (sudo) |
| `install.yml` | the machine running Ansible, or `target_hosts` | The roles named in `roles_to_run` (`just install just,pnpm [--hosts coder-1,hp]`); not in `site.yml` |
| `site.yml` | everything | The playbooks above in turn |
| `store-bws-token.yml` | one host | Stores a bws access token (keychain or a 0600 file) |
| `store-gitlab-token.yml` | one host | Stores a GitLab token in git's credential helper |

## Roles

| Role | Installs or configures |
|---|---|
| `release_install` | Shared: a pinned, checksum-verified release file into `~/.local/opt/<name>/<version>`, its commands in `~/.local/bin` |
| `uv`, `pnpm`, `go`, `gh`, `just`, `helm`, `kubectl`, `k9s`, `kind`, `tofu`, `argocd_cli`, `bws` | The tool, from its release files |
| `python` | A uv-managed Python as `python3` |
| `pre_commit`, `ansible_core`, `ansible_lint`, `molecule` | The tool as a uv tool |
| `nodejs` | nvm, Node.js and global npm packages |
| `pi`, `claude_code` | Coding agents |
| `antigravity_cli` | Google's Antigravity CLI (`agy`), from its release files |
| `t3code`, `orca` | Agent servers, optionally as systemd user services; `t3code` also turns on its providers |
| `tailscale` | Tailscale as a user service, userspace networking (not in a playbook yet) |
| `podman_docker` | Rootless Podman as a Docker drop-in |
| `shell`, `git_config`, `ssh_config`, `vscode_settings`, `macos_settings` | Config files |
| `claude_md` | The global `~/.claude/CLAUDE.md` |
| `bws_helpers` | `bws_upsert_secret.sh`, and `BWS_ACCESS_TOKEN` in interactive shells (stored by `store-bws-token.yml`) |
| `argocd_bootstrap` | Argo CD on a fresh cluster |

## Add a host

- **A Proxmox VM or container:** give it `ansible_groups` in 01-opentofu,
  apply, then `just inventory`, which rewrites `inventory/proxmox.yml`.
- **Anything else:** add it to `inventory/hosts.yml` with `ansible_host` and
  `ansible_user`.

## Update a tool

Set the new version and fill in the checksums: `just bump helm 3.22.2`. The
`# renovate:` comment above each version says where its releases are published.
