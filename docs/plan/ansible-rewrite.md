# Rewrite 02-ansible with standard Ansible structure

Issue: #19
Status: done. Built in `02-ansible-rewrite/`, applied to every host,
then renamed to `02-ansible/` (#128); see "Changes while building it"
for where it differs from the first plan.

## Why

`02-ansible` grew without a plan. It uses a custom `target_hosts` variable
where Ansible has `--limit`, and keeps a `sync.yml` wrapper for every tool.
Role variables have no prefix, and `.ansible-lint-ignore` hides those
warnings. Each role downloads and checks files in its own way, and the roles
have no tests. Adding a tool means copying the most similar role. The
mistakes that come with that, such as missing checksums, rc-file edits or a
broken `--check`, only show up when the role runs against a real host.

The goal is a clean rewrite of the same setup: standard Ansible layout, one
role per tool, a single download path that checks every file, and Molecule
tests.

## Options

These are the decisions made so far. Rejected alternatives are listed with
the reason.

### Layout

```
02-ansible/
├── ansible.cfg                  # inventory, roles_path, collections_path, vault password file
├── requirements.yml             # Galaxy roles and collections, all pinned
├── justfile                     # short commands: just run dev_servers coder-1 pnpm
├── .ansible-lint                # profile: production; no ignore file
├── .yamllint
├── CLAUDE.md                    # layout, rules, "add a tool role" recipe
├── README.md                    # role → purpose table, how to run
├── inventory/
│   ├── hosts.yml
│   ├── group_vars/<group>/{vars,vault}.yml
│   └── host_vars/<host>/vars.yml
├── playbooks/
│   ├── site.yml                 # imports the group playbooks below
│   ├── workstations.yml         # one playbook per group: configures its hosts
│   ├── dev_servers.yml
│   ├── podman_docker.yml
│   ├── k3s_cluster.yml
│   ├── dns.yml
│   └── store-bws-token.yml, store-gitlab-token.yml   # procedures
├── roles/                       # one role per tool, flat
│   ├── release_install/         # shared download role
│   ├── shell/ git_config/ ssh_config/ vscode_settings/ macos_settings/
│   ├── go/ gh/ pnpm/ uv/ helm/ kubectl/ k9s/ kind/ tofu/ argocd_cli/ just/
│   ├── nodejs/ python/ pre_commit/ bws/ claude_code/ pi/
│   ├── ansible_core/ ansible_lint/ molecule/
│   ├── t3code/ orca/ docker/ podman_docker/ tailscale/
│   └── argocd_bootstrap/
├── molecule/                    # shared Molecule settings and prepare step
└── scripts/                     # bump-release.sh, inventory.py, syntax-check.sh
```

Each role has `defaults/main.yml`, `vars/main.yml` (values worked out from
the defaults), `tasks/`, `meta/main.yml` (platforms, `galaxy_tags`,
dependencies), `meta/argument_specs.yml` and `molecule/default/`. It adds
`templates/` and `handlers/` only when it needs them.

### Layers

- **A role** says how to set up one thing on any host. It knows nothing about
  inventory.
- **The inventory** says which machines exist, and their settings.
- **A playbook** says which roles run on which hosts, in what order. Playbooks
  stay thin. A task belongs in a playbook only when it coordinates hosts:
  ordering across hosts, passing data between them, or `serial` restarts.
  "Set up X on this host" belongs in a role.
- **Naming:** a playbook that configures hosts is named after its group
  (`dev_servers.yml` for group `dev_servers`), as Ansible's own docs do. A
  playbook for a one-off procedure is named by its action
  (`rotate-ssh-key.yml`, `backup-k3s.yml`).

### One role per tool

- **Chosen:** every tool is its own role, even a 15-line one. Each tool gets
  its own version pin, argument checks, Molecule scenario and tag.
- **Rejected:** one role per package manager or install method, such as a
  `cli_tools` role that loops over a list, or `uv_tools` entries. That puts
  unrelated tools in one role.
- A tool installed by another tool is still its own role, with that tool as a
  `meta` dependency. For example, `pre_commit` depends on `uv`.

### All roles top-level, no collections of our own

- **Chosen:** every role lives flat in `roles/`, so each one is at
  `roles/<name>/`. That includes the Ansible toolchain (`ansible_core`,
  `ansible_lint`, `molecule`), which was going to be a `homelab.ansible`
  collection.
- **Rejected:** grouping roles into collections (`homelab.devtools`,
  `homelab.k8s`, …). That means deep paths
  (`collections/ansible_collections/<ns>/<name>/roles/<role>`), `galaxy.yml`
  boilerplate and longer names, all to gain packaging we don't use.
- Moving a role into or out of a collection is a folder move plus renaming
  its references in playbooks, `meta` dependencies and `include_role`.
  `--syntax-check` in CI catches any reference that was missed. The Molecule
  scenario moves between `roles/<role>/molecule/` and the collection's
  `extensions/molecule/`. If a suite of roles ever needs packaging, it can
  move into a collection then.
- **Later (#65):** that happened. The generic tool roles moved to the
  `alextio.user_devtools` collection, published to Galaxy from
  [alextio/devtools](https://github.com/alextio/devtools); `roles/` keeps
  the homelab's own. See [02-ansible/CLAUDE.md](../../02-ansible/CLAUDE.md).

### Shared download role: `release_install`

This role is for any tool published as a file at a fixed URL with a known
checksum: GitHub releases, `go.dev/dl`, `get.helm.sh`, `dl.k8s.io`. A tool
role passes in:

| Variable | Meaning |
|---|---|
| `release_install_name`, `_version` | Where it goes: `~/.local/opt/<name>/<version>/` |
| `release_install_url`, `_sha256` | What to download, and its checksum (required) |
| `release_install_links` | Command name → path in the release; linked into `~/.local/bin` |
| `release_install_completion` | Optional command that prints bash completion; written to `~/.local/share/bash-completion/completions/<name>` |
| `release_install_environment` | Optional environment (the tool's privacy switches): each command becomes a small wrapper script that exports it, instead of a symlink |

What `release_install` does:
- **Installs only when needed.** It skips everything when that version is
  already installed, and removes older versions after an install.
- **Keeps dry runs working.** `--check` passes on a fresh host: steps that
  need the download are skipped in check mode.
- **Unpacks** a bare binary, `.tar.gz`, `.zip` or `.tar.xz`. `.tar.gz` uses
  `unarchive` (Debian and Ubuntu mark `tar` and `gzip` as Essential). `.zip`
  and `.tar.xz` are unpacked with the host's own Python (`python3 -m
  zipfile` / `tarfile`), which Ansible needs anyway, so no host needs
  `unzip` or `xz` (bws ships only `.zip`, gh only `.zip` for macOS).
- **Uses `~/.local/opt`,** not `~/.local/share`: tools keep their own data
  in `~/.local/share` (`PNPM_HOME` is `~/.local/share/pnpm`, uv's tools are
  in `~/.local/share/uv`), and removing "older versions" there would delete
  it. It also only removes version folders it made (they hold a
  `.release_install` marker, written last, so a folder without one is a
  partial install that gets redone).
- **Needs no sudo.** It doesn't depend on `andrewrothstein.unarchivedeps` or
  any role that installs packages. If a tool someday has only an awkward
  format, the role can unpack on the controller (`delegate_to: localhost`)
  and copy the result over. Build that only when a tool needs it.

A tool role is its version and checksums in `defaults/`, a call to
`release_install`, and its own extra steps. Those are the `shell.d` PATH file
for go and pnpm, extensions for gh, and the wrapper and service for orca.

### Updates: Renovate plus `bump-release.sh`

- **Renovate** finds new versions and opens a PR for each. It reads
  `requirements.yml`, GitHub Actions, pre-commit hooks and the Helm charts
  in `03-argocd-kubernetes` without extra setup. For a tool role's version,
  a comment above the variable tells it where to look:
  ```yaml
  # renovate: datasource=github-releases depName=pnpm/pnpm
  pnpm_version: "12.26.0"
  ```
- **`scripts/bump-release.sh <role> <version>`** sets `<role>_version`,
  works out each platform's URL with the role's own `vars/main.yml`,
  downloads the file and writes its sha256 into `<role>_sha256`. Computing
  it from the download works for every project the same way, whatever
  format its checksum file has (spot-checked against the published files
  for uv, helm, go and tailscale). Renovate can't compute
  checksums of release files, so a Renovate PR alone would pair a new
  version with old checksums, and the role would fail.
- **They connect through CI.** A GitHub Action runs on each Renovate PR,
  calls `bump-release.sh` and pushes the checksum commit to the same PR.
  The hosted Renovate app can't run commands itself. Self-hosted Renovate
  could, with `postUpgradeTasks`.
- **Rejected:** letting `get_url` fetch the checksum file at install time
  (`checksum: sha256:https://…`). The checksum would then come from the
  same server as the file, so it catches broken downloads but not a
  tampered release. Checksums stay pinned in the repo.

Tools installed some other way:
- **A package manager** (`uv tool`, `uv python`, npm): the tool's own role,
  depending on the manager's role.
- **A vendor install script** (Claude Code): its own role. It checks the
  installed version first, fetches the script from a pinned URL with a
  checksum where possible, and passes the script's no-modify-path option.
  `--check` can't preview what the script will do. Use release files
  instead whenever the vendor publishes them (uv does).

### Galaxy roles for release tools: not adopted

I checked andrewrothstein's per-tool roles (kubectl, kind, go, node, argocd,
k9s, gh, opentofu, kubernetes-helm) in December 2026.

- **kubectl** fits: `kubectl_privilege_escalate: false` and
  `kubectl_install_dir` let it install without sudo.
- **go** can turn sudo off, but it pulls in `unarchivedeps`, which installs
  OS packages with sudo by default.
- **kind, k9s, gh, opentofu, argocd and node** hardcode `become: true`, so
  they need sudo whatever you set.
- **kubernetes-helm** hasn't been updated since 2023.
- **One maintainer** keeps all of them, with 0 to 12 stars per repo.

Decision: use `release_install` for every release tool, kubectl included. One
pattern is worth more than saving one role. No Galaxy collection installs
ansible-core, ansible-lint or molecule per user. `geerlingguy.pip` installs
system-wide with sudo, so the `ansible_core`, `ansible_lint` and
`molecule` roles use `uv tool install`.

### PATH

- Only the `shell` role writes `.bashrc`, `.bash_profile` and `.zshrc`.
- Every role makes sure each command it installs is on PATH. A link in
  `~/.local/bin` is enough, because `shell` puts that folder on PATH.
  Anything else (a tool's own bin folder, a version manager) gets a
  `~/.config/shell.d/<role>.sh` file from the role. Examples: `pnpm.sh`
  (`PNPM_HOME/bin`), `go.sh` (`GOBIN`, or `~/go/bin`), `nvm.sh`.
- Shells stay as they are: bash on Linux, zsh on macOS (bash is the user's
  shell). Rejected: zsh everywhere, which needs sudo to install and to make
  it the login shell, and bash everywhere. `shell.d` files must be POSIX,
  so both shells load them, and are tested in bash.
- `~/.config/shell.d/` is a standard Unix drop-in folder, like
  `/etc/profile.d/` or Fedora's `~/.bashrc.d/`: each role adds its own file
  instead of editing an rc file.
- Molecule's verify step checks the PATH rule:
  `bash -ic 'command -v <tool>'` as the target user.

### Telemetry off by default

Every role that installs a tool turns off the tool's telemetry and error
reporting. If a tool can't turn them off, its role says so. Rules:
- **Use a switch the tool reads on every run** over a stored setting, which
  the tool or a client can change back. That means an environment variable
  in a `~/.local/bin` wrapper or in the service's environment, as the orca
  role does. A `shell.d` file only covers interactive shells, not services
  or scripts.
- **One variable per role, `<role>_privacy_env`,** in
  `roles/<role>/defaults/main.yml`. It's a dict of the tool's own opt-out
  environment variables, one per channel, all set to off. The role writes
  them wherever the tool runs (wrapper, service environment). A host turns
  one channel back on by overriding the dict in `host_vars` or
  `group_vars`. Use the tool-specific variables (`GH_TELEMETRY`,
  `DISABLE_ERROR_REPORTING`), which tools check before `DO_NOT_TRACK`.
  Add `DO_NOT_TRACK=1` as well, for channels the tool has no specific switch
  for.
- **Molecule's verify step checks it,** for example the service's
  environment, or the tool's own status command.

What each current tool does (checked December 2026):

| Tool | Telemetry | How to turn it off |
|---|---|---|
| orca | on | `DO_NOT_TRACK=1`, `ORCA_TELEMETRY_DISABLED=1` (the role's wrapper already sets these) |
| t3code | on: usage events to `ingest.t3.codes`, relay traces to Axiom | `DO_NOT_TRACK=1` or `T3CODE_TELEMETRY_ENABLED=false`, in `t3_service_env` and for the CLI |
| claude_code | metrics on; error reports on for Pro/Max/Ultra sign-ins | **Left on, by choice** (`claude_code_privacy_env: {}`). The switches, if that changes: `DISABLE_TELEMETRY=1` (also turns off feature flags, which can make Remote Control unavailable), `DISABLE_ERROR_REPORTING=1` |
| gh | yes (`internal/telemetry`) | `GH_TELEMETRY=0` or `DO_NOT_TRACK=1` (env wins), or the `telemetry` config value |
| go | collected locally; uploads only if you opt in | `go telemetry off` stops local collection too |
| pnpm, uv, bws | none found in their source | — |
| pi | OpenTelemetry tracing in `packages/ai`; no default destination found yet | check when porting |
| node/npm, docker, podman, kubectl, helm, k9s, kind, tofu, argocd | not checked yet | check when porting each role |

### Inventory and playbooks

Inventory moves from `inventory.ini` to `inventory/hosts.yml`, with
`group_vars/` and `host_vars/` next to it. Groups are by purpose:
`workstations` (the Mac), `dev_servers` (coder-1, hp,
homelab-devcontainer), `podman_docker`, `k3s_cluster` (`server`/`agent`)
and `dns`. `homelab-devcontainer` leaves `dev_servers` once the dev
container runs its own playbook (see "Later").

**Generated inventory for Proxmox hosts.** `01-opentofu` already has an
`inventory` output (`proxmox/outputs.tf`), built from each VM's and
container's `ansible_groups`, and nothing reads it yet. A script
(`just inventory`) writes `tofu output -json inventory` to
`inventory/proxmox.yml`, next to the hand-written `hosts.yml`, and Ansible
reads both. Adding a Proxmox host then takes only an OpenTofu change. The
output has each host's IP, type and groups. It has no SSH user, so
`ansible_user` comes from `group_vars`. The script stops on an IP of
`pending`, which means the VM hasn't reported its address yet. The
Mac and hosts outside Proxmox stay in `hosts.yml`.

| Old | New |
|---|---|
| `nodejs/sync.yml`, `pnpm/sync.yml`, … (one per tool) | roles listed in `dev_servers.yml` / `workstations.yml`, each with a tag |
| `shell`, `zsh`, `git`, `ssh`, `vscode`, `macos` playbooks | roles `shell` (bash and zsh), `git_config`, `ssh_config`, `vscode_settings`, `macos_settings` |
| `k3s-argocd/sync.yaml` | `k3s_cluster.yml` (the collection's `prereq`, `k3s_server` and `k3s_agent` roles, then the `argocd_bootstrap` role on `k3s_server[0]`) |
| `k3s-argocd/secrets.yaml` | dropped; a task in `k3s_cluster.yml` creates the Bitwarden token Secret |
| `ssh/keypair-regen.yml` | dropped (see "Recommendation: SSH keys") |
| `dns/sync.yml` | `dns.yml`, which sets up AdGuard Home only |
| — | `site.yml`: the standard name for "everything" |

The Mac is a host in `workstations` with a list of tools to install: the
same tool roles as the dev servers, Homebrew packages as a list variable,
and `macos_settings` for the key remap and `defaults`.

Ansible runs on the Mac itself for the Mac. The inventory names the host
`macbook` with `ansible_connection: local`, rather than using `localhost`,
which means whatever machine runs Ansible. Run from the dev container,
`localhost` is the container. `workstations.yml` starts by asserting
`ansible_facts['system'] == 'Darwin'`, so it can't configure the wrong
machine. Reaching the Mac over Tailscale SSH stays possible later by
setting `ansible_host`.

### Running playbooks

A `justfile` replaces `run.sh`. `just run dev_servers coder-1 pnpm`
runs
`ansible-playbook playbooks/dev_servers.yml --limit coder-1 --tags pnpm`.
The host and tags default to `all`, which are also Ansible's own defaults.
The recipes only pass standard flags, so the raw command always works.
`ansible.cfg` supplies the inventory, roles path and vault password file.
`target_hosts`, `-H` and `run.sh` go away. `just` gets installed by its own
`just` role and in the dev container.

```just
# Show the recipes
default:
    @just --list

# Run a playbook: just run dev_servers coder-1 pnpm
run playbook host="all" tags="all" *args:
    ansible-playbook playbooks/{{playbook}}.yml --limit {{host}} --tags {{tags}} {{args}}

# Dry run with diff: just check dev_servers coder-1 pnpm
check playbook host="all" tags="all" *args:
    ansible-playbook playbooks/{{playbook}}.yml --limit {{host}} --tags {{tags}} --check --diff {{args}}

# List a playbook's tags: just tags dev_servers
tags playbook:
    ansible-playbook playbooks/{{playbook}}.yml --list-tags

# Show the inventory as a tree
hosts:
    ansible-inventory --graph

# Install the Galaxy roles and collections in requirements.yml
deps:
    ansible-galaxy install -r requirements.yml

# Lint and syntax-check, as CI does
lint:
    yamllint .
    ansible-lint
    for p in playbooks/*.yml; do ansible-playbook --syntax-check "$p" || exit 1; done

# Update a release tool: just bump helm 3.20.0
bump role version:
    scripts/bump-release.sh {{role}} {{version}}

# Edit a vault file: just vault group_vars/k3s_cluster
vault path:
    ansible-vault edit inventory/{{path}}/vault.yml
```

### k3s: adding servers and agents

The `k3s.orchestration` collection already covers this:
- **Inventory:** the groups come from `ansible_groups` in OpenTofu, which
  uses `k3s_server` and `k3s_agent`. Set the collection's `server_group` and
  `agent_group` to those names, as the current playbook already does with
  `server_group: k3s_server`.
- **Adding a node:** create the VM in `01-opentofu` (`vm_id` ≥ 1000) with
  `ansible_groups`, run `just inventory`, then
  `just check k3s_cluster` and `just run k3s_cluster`. Leave the existing servers in the run. The collection restarts a
  node only when its config changed.
- **Token:** store `token` in the k3s group's `vault.yml`, copied
  once from `/var/lib/rancher/k3s/server/token`. Joins then don't need to
  read it from the first server.
- **More servers** means embedded etcd, which needs an odd number of servers
  (1 → 3). The current single server probably uses SQLite. k3s converts it
  when it restarts with `cluster-init`, so back up `/var/lib/rancher/k3s/server`
  first. Restart servers one at a time on later runs with
  `-e k3s_server_serial=1`.
- **The Bitwarden bootstrap token:** `k3s-argocd/secrets.yaml` is
  dropped. Its main job was creating `external-secrets/bitwarden-access-token`,
  the token External Secrets uses to fetch every other secret from
  Bitwarden. A running cluster already has it, but a new or rebuilt one
  needs it before any ExternalSecret can sync. So `k3s_cluster.yml` gets a
  task, between the k3s plays and `argocd_bootstrap`, that creates that one
  Secret from the vault. It's specific to this homelab, so it stays in the
  playbook. `argocd_bootstrap` stays generic: chart version, namespace and
  values come from its defaults, with nothing about Bitwarden or this repo.
- **API address:** it stays the first server's IP. A virtual IP with kube-vip
  is a later step.

### Testing

- **Molecule:** every role has a scenario. It runs the role (converge),
  checks that a second run changes nothing (idempotence), then runs verify,
  on Debian 13. It runs in GitHub Actions only, with the docker driver,
  because the dev container has no container runtime.
- **macOS:** roles that only apply to the Mac (`macos_settings`, the zsh part
  of `shell`) can't run in a container, so they rely on `--check`.
- **CI:** `--syntax-check` on every playbook, `ansible-lint` on the
  production profile, a check that every `vault.yml` is encrypted,
  gitleaks, and Molecule.

### Migration

The rewrite is built in `02-ansible-rewrite/`, next to `02-ansible/`, and
lands as **one PR** from a branch off `main`. The `ansible` workflow only
watches `02-ansible/**`, so the PR adds a workflow for
`02-ansible-rewrite/**`, with Molecule for every role.

The commits follow this order, so the PR can be reviewed one commit at a
time:

1. **Skeleton:** `ansible.cfg`, inventory and the `just inventory` script,
   `requirements.yml` (pin `community.crypto` and `ansible.posix`, and drop
   `geerlingguy.nfs`), lint, pre-commit, the `justfile`, the CI workflow
   with Molecule, and the new CLAUDE.md with the "add a tool role" recipe.
2. **`release_install`, `uv` and `pnpm`.** This sets the pattern for every
   role after it, so it gets the closest review.
3. **Release-file tools:** go, gh, helm, kubectl, k9s, kind, tofu,
   argocd_cli, just.
4. **Other install methods:** nodejs, python, pre_commit, ansible_core,
   ansible_lint, molecule, bws, pi, claude_code.
5. **Config roles:** shell, git_config, ssh_config, vscode_settings,
   macos_settings, and `workstations.yml`.
6. **Services:** t3code, orca, docker, podman_docker, tailscale.
7. **Cluster and DNS:** `k3s_cluster.yml`, `argocd_bootstrap`, the
   Bitwarden token task, `dns.yml`.
8. **Updates:** Renovate config, `bump-release.sh` and the GitHub Action
   that fills in checksums.

**Before merging:** for each host, `--check --diff` with the new tree shows
no changes (output in the PR body; the Mac's is run on the Mac).

**After merging:** a second, small PR deletes `02-ansible/`, renames
`02-ansible-rewrite/` to `02-ansible/` and updates the CI workflow paths.
It's separate so that the old setup stays usable until the new one has
been applied to each host. Done in #128. The old rootless Docker role
wasn't ported (no host needs it), and `bws/package-skill.yml` was
replaced by the skill in the root `.claude/skills/bws-upsert-secret/`,
which calls the `bws_upsert_secret.sh` that `bws_helpers` installs.

### Tailscale

A `tailscale` role installs Tailscale, starts its daemon (tailscaled) and
leaves the host ready to join the tailnet. It's in `alextio.user_devtools`.
`full_devtools.yml` installs only the commands; the service stays off until
the open questions below are settled.

**Two modes.** Only `userspace` is built; `system` is left out for now
(see Open questions), so there's no `tailscale_mode` yet.

| | `system` | `userspace` (default) |
|---|---|---|
| Install | Tailscale's apt repository, version pinned | static release (`pkgs.tailscale.com`, `.tgz` with a `.sha256` next to it) through `release_install` |
| Daemon | root `tailscaled.service`, with a tun device | systemd user service: `tailscaled --tun=userspace-networking`, state and socket in `~/.local/share/tailscale`, a `~/.local/bin/tailscale` wrapper that points at the socket. Needs lingering to start at boot. |
| Needs sudo | yes | no |
| What works | everything: the host's programs reach the tailnet, subnet routes, exit node, Tailscale SSH as any user | the host is reachable over Tailscale SSH (as this user only) and `tailscale serve`. Programs on the host can't open connections into the tailnet. |

Userspace is the default because it needs no sudo and keeps the host's
programs out of the tailnet. That matters on coder-1, which runs untrusted
code. It's the same setup the dev container already uses. A host that must
route for others (the subnet router for `192.168.4.0/22`) uses `system`.

**Joining the tailnet:**
- **With an auth key:** if `tailscale_authkey` is set (from the vault), the
  role runs `tailscale up` while the host isn't logged in yet. Use a key
  that's tagged (tagged nodes don't expire), pre-approved, not reusable
  and not ephemeral.
- **Without one:** the role stops at "daemon running, not logged in" and
  prints the `tailscale up` command to run by hand, as the dev container's
  start script does.
- **Settings:** `tailscale_up_args` (hostname, `--ssh`, `--accept-dns`,
  `--accept-routes`) in `host_vars`. Subnet routes wait for system mode. Once logged in, the role re-applies changed settings with
  `tailscale set`, and never logs in again.

**Telemetry:** tailscaled uploads its logs to Tailscale by default.
`tailscale_privacy_env` turns that off with `--no-logs-no-support` (in
tailscaled's source: "disable log uploads; this also disables any
technical support").

**Molecule:** userspace mode is tested fully in CI, apart from logging in.

**Galaxy:** `artis3n.tailscale` (151 stars, maintained) was checked in
December 2026 and not adopted. It installs only from the apt repository
with root, installs the newest version by default (`state: latest`), and
its check-mode bug (issue #34) is still open.

### Later: the dev container runs a playbook

After the rewrite, once the roles have tests, the dev container's
post-create scripts become one playbook:
- **One bootstrap script stays** in post-create. It installs uv, then
  Ansible, then runs
  `ansible-playbook playbooks/devcontainer.yml -c local -i localhost,`.
- **`devcontainer.yml` lists the same roles** as
  `dev_servers.yml`, so versions and checksums live in one place. It
  also fixes the dev container downloads that have no checksum today (helm,
  k9s, tofu, argocd, kubectl, which also isn't pinned).
- **The post-start scripts stay.** Containers have no systemd, so they keep
  starting tailscaled, the orca server and herdr-core. Roles that set up a
  service need a switch to install only, as `orca_service: false` does.
- **What changes:** `homelab-devcontainer` leaves the inventory, because
  the container configures itself locally. The rule in `02-ansible`'s
  CLAUDE.md that dev containers keep their own setup in `.devcontainer/`
  gets replaced.
- **The cost:** a slower post-create, which installs Ansible and runs a
  playbook instead of a few curl commands.

### Recommendation: SSH keys (not decided)

`ssh/keypair-regen.yml` is dropped and not replaced for now. It only made a
key on `localhost` if one was missing and authorized it on the servers. It
never rotated anything, and `-e target_hosts` broke it. When key management
comes back, these are the recommendations:

- **Why it matters:** the private keys are files on disk, one of them in the
  dev container where coding agents run. Rotation limits how long a stolen
  key stays useful.
- **An `authorized_keys` role** holds the allowed public keys per user in
  `group_vars` and writes `authorized_keys` with `exclusive: true`, so a key
  not in the list is removed. It runs with each group's playbook.
- **A `rotate-ssh-key.yml` procedure:** generate the new key on the client,
  add it to the list next to the old one and apply, check that every host
  accepts it (`ansible.builtin.ping` with `ansible_ssh_private_key_file`
  set to the new key), and only then remove the old key and apply again.
  If the check fails, the old key still works, so a failed run can't lock
  you out. The Proxmox console is the fallback.
- **Keys that can't be copied:** keep the Mac's key in the Secure Enclave
  or on a YubiKey, or use Bitwarden's SSH agent. There's no key file to
  steal, only a key to use while the device is unlocked.
- **Later: SSH certificates.** A certificate authority (step-ca, logging in
  through the existing Dex) signs keys for a few hours, and hosts trust the
  authority instead of listing keys. A stolen key then stops working on its
  own, so nothing needs rotating. It needs a one-time sshd change on each
  host, which needs sudo.
- **Not covered by Ansible:** GitHub keys, the Proxmox host's root login and
  the keys OpenTofu uses. Each needs its own steps.

### Changes while building it

- **Renovate removed** (2026-12-07; not used for now): `renovate.json`,
  `renovate-checksums.yml` and `bump-changed.sh` are gone. Versions are
  bumped by hand with `just bump <role> <version>`. The `# renovate:`
  comments stay: they say where each version comes from, and Renovate
  reads them again if it comes back.
- **k3s.orchestration 1.3.0,** not 1.2.2: `k3s_server_config_mode` and
  `k3s_server_serial` only exist from 1.3.0, which also restarts k3s only
  when its files changed. `k3s_cluster.yml` runs the collection's roles in
  its own plays, because the collection's `site.yml` hardcodes the groups
  `server` and `agent`. The join `token` isn't in the vault yet: the
  collection reads it from the first server, and `group_vars` says how to
  pin it.
- **Wrappers for telemetry switches** live in `release_install`
  (`release_install_environment`), so gh and orca get the same wrapper.
  t3code has its own (`~/.local/bin/t3` around the install script's
  launcher, which now lives in `~/.local/opt/t3code/bin`).
- **t3code no longer installs its providers.** The playbook lists `pi` and
  `claude_code` before `t3code`, so each keeps its own tag.
- **`orca_service` defaults to false,** like `t3code_service`; coder-1
  turns t3code's on in `host_vars` (Orca's server needed too much of its
  RAM, #94). The dev container and hp get the CLIs only.
- **`DOCKER_HOST` left** the shell role's `00-common.sh`. It set it to
  rootless Docker's socket unconditionally, and since it loads first,
  `podman-docker.sh` never replaced it on coder-1. Only `podman_docker`
  sets it now.
- **ssh_config:** the tmux `RemoteCommand` is a separate `<host>-tmux`
  entry. In the old template, `Match exec` ended the `Host` block, so every
  later host got the `RemoteCommand`, which breaks `ssh host cmd` (and
  Ansible from the Mac).
- **git_config:** `core.hooksPath` is opt-in (`git_config_hooks_path`). A
  global hooks folder replaces every repository's own hooks, and
  `pre-commit install` refuses to run with it set. The folder had no hooks.
  The GitLab token prompt is a procedure, `store-gitlab-token.yml`.
- **Dropped:** the `uv_tools` list (yamllint, yamlfix, djlint; give one a
  role if it's still wanted), `package-bws-skill.yml` (its target,
  `03-argocd-kubernetes/.claude/skills`, no longer exists), and
  `group_vars/all`'s unused `current_username`.
- **`tailscale` moved to `alextio.user_devtools`** (0.7.0).
  `full_devtools.yml` installs only its commands (`tailscale_service` is
  off); which hosts run the daemon and join is still open.
- **Left out:** the `docker` role (rootless Docker; the old docker
  playbook ran on every host), for good, since no host needs it; and
  Tailscale's system mode, to come back later: see Open questions.
- **No Molecule scenario:** `macos_settings` (macOS only) and
  `argocd_bootstrap` (needs a cluster). Both rely on `--check`.

## Security

- **Downloads:** `release_install` requires a sha256 for every file, so a
  tampered or swapped download fails the run. The checksum proves the file
  matches what the project published. It doesn't make the project's release
  trustworthy. Updates go through `bump-release.sh` and a reviewed PR.
- **Galaxy:** every Galaxy role and collection is pinned in
  `requirements.yml`. The sudo-only Galaxy roles were rejected, which keeps
  sudo out of installing user tools.
- **Vendor install scripts** run code that `--check` can't preview. They're
  limited to tools with no release files, fetched from a pinned URL with a
  checksum where possible, and must not edit rc files.
- **PATH order:** a `shell.d` file that puts a folder first on PATH lets
  anything installed there replace a system command. `pnpm.sh` does this.
  `go.sh` appends instead.
- **k3s token:** moves into the vault. It lets anyone join a node to the
  cluster, so set `k3s_server_config_mode: "0600"`. The collection writes it
  to `/etc/rancher/k3s/config.yaml` at `0644` by default, which any local
  account can read.
- **Molecule:** it runs in GitHub Actions only, so test containers never run
  on the homelab hosts. CI has no vault password and no LAN access.
- **The Mac:** Ansible runs on the Mac itself, so the dev container needs no
  SSH access to the Mac. Turning on Tailscale SSH to the Mac later would
  change that: anything that takes over the dev container would reach the
  Mac too.
- **Telemetry:** roles turn it off by default, so tools don't send usage
  data, error reports or relay traces about these hosts to their vendors.
  Turning off Claude Code's telemetry also turns off its feature flags.
- **Generated inventory:** `just inventory` reads OpenTofu's output. That
  output includes no secrets, only names, addresses and groups.
- **Tailscale:** a node in the tailnet can be reached by whatever the
  tailnet policy allows, and in system mode its own programs can reach the
  tailnet too. Every node gets a tag, and the policy limits what each tag
  may reach and be reached by. The node key in the state folder is the
  node's identity: whoever copies it is that node. The role makes the
  folder `0700`. Auth keys live only in the vault, are single-use and
  pre-approved, and `tailscale up` never logs them.
- **Unchanged:** vault files stay encrypted, and the vault password stays in
  `.vault_pass` (gitignored).

## Open questions

- **Tailscale system mode (left out for now):** the root daemon with a tun
  device, for a subnet router or exit node. Its Molecule scenario needs the
  apt repository set up without gpg or python3-debian (a plain `.sources`
  file works).

- **Tailscale per host** (before turning on `tailscale_service` for any host): which
  hosts join, which mode each uses, and which
  host is the subnet router (the old repo used a `tailscale` group for it).
  Is the Mac in scope, or does the Tailscale app stay installed by hand?
  Log in with auth keys from the vault, or by hand?
- **Install paths:** clean break (built that way). `release_install` uses
  `~/.local/opt/<name>/<version>`, and its links and wrappers in
  `~/.local/bin` replace the old ones on the first run. Delete the old
  folders once by hand: `~/.local/go`, `~/.local/share/pnpm-release` and
  `~/.local/share/orca-server`.
- **`geerlingguy.nfs`:** removed from `requirements.yml` (built that way),
  since nothing uses it. When the NFS server in `01-opentofu` is built,
  write an `nfs_server` role. The Galaxy role is about 25 lines of tasks:
  it installs the packages, writes `/etc/exports` from a list, and starts
  the service. Doing that ourselves costs little and gets us full module
  names and our own tests.
- **Non-interactive shells:** proposed: leave as is. `.bashrc` stops early
  in non-interactive shells, so `shell.d` files don't load for
  `ssh host cmd`, Ansible's own SSH commands or scripts. Loading them there
  would load nvm and export `BWS_ACCESS_TOKEN` in every Ansible task's
  shell. Scripts and services set their own PATH, as t3code and orca do.
