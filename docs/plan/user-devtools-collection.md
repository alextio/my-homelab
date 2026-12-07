# Publish the generic tool roles as a collection

Issue: #65
Status: planned
Depends on: a Galaxy namespace and API token (phase 0).

## Why

Most roles in `02-ansible-rewrite/roles/` aren't about the homelab. They
install a developer tool for one user, without sudo, from a pinned and
checksummed release file. Other people could use them, and so could
machines that aren't in this inventory. Right now the only way to reuse
them is to copy the folder.

[ansible-rewrite.md](ansible-rewrite.md) rejected collections of our own
("packaging we don't use") and said a group of roles could move into one if
it ever needed packaging. Publishing them is that need. The cost is a
second repo, a release step, and a version pin in homelab, while these
roles are still expected to change often. Most of this plan is about
keeping that cost low: edits run straight from a local checkout, releases
are automated, and bumping the pin is a one-line change.

## Options

### Where the collection lives

1. **A separate repo, `alextio/user_devtools`, published to Galaxy
   (preferred).** Homelab pins a released Galaxy version, always: never a
   commit SHA or a branch. For development, a local checkout goes ahead of
   the pinned copy on the collections path (`just dev`). Galaxy versions
   can't be changed, a version is a simple pin to bump, and other people can find the
   collection.
2. **A separate repo, pinned by git only.** `type: git` with a SHA or tag in
   `requirements.yml`. No token and no publishing step. Tags can be
   moved unless a ruleset protects them. Not
   chosen: homelab pins only Galaxy releases.
3. **The collection inside my-homelab**, under
   `02-ansible-rewrite/collections/ansible_collections/alextio/user_devtools/`,
   published from there. This has no round trip for a change, but the
   Galaxy page and its issues point at the whole homelab. Not chosen: the
   user wants a separate repo.
4. **Standalone Galaxy roles, one repo each.** Every tool role depends on
   `release_install`, so this means about 20 repos and a cross-repo
   dependency for each. Rejected.

### Name

The repo and the collection have the same name. Collection names allow only
lowercase letters, digits and underscores, so both are **`user_devtools`**:
the repo `alextio/user_devtools` and the collection `alextio.user_devtools`.
GitHub accepts the underscore. The local clone's folder,
`ansible_collections/alextio/user_devtools`, then matches both.

### License

**MIT**, for the collection and every role in it: a `LICENSE` file at the
root and `license: [MIT]` in `galaxy.yml`. The roles' `license: proprietary`
goes away with `galaxy_info` (phase 3).

### Which roles move

| Move | Stay in homelab |
|------|-----------------|
| `release_install` | `shell` (writes rc files; personal aliases and scripts) |
| Release-file tools: `argocd_cli`, `bws`, `gh`, `go`, `helm`, `just`, `k9s`, `kind`, `kubectl`, `orca`, `pnpm`, `tofu`, `uv` | `git_config`, `ssh_config`, `vscode_settings`, `macos_settings`, and the new `claude_md` and `bws_helpers` (personal settings; see "Generic defaults") |
| Package-manager tools: `nodejs`, `python`, `pre_commit`, `ansible_core`, `ansible_lint`, `molecule`, `pi`, `t3code`, `claude_code` | `tailscale` (auth and a userspace daemon), `podman_docker` (needs sudo), `argocd_bootstrap` (needs the cluster) |

Users are expected to pick the roles they want, not install everything:
installing the collection copies every role, but a play runs only the
roles it names. So the niche roles (`orca`, `t3code`, `pi`) move too; they
cost a user nothing but a line in the role list. Each role has to work on
its own: anything it needs is a `meta/main.yml` dependency (as `pi` →
`nodejs`) or a clear failure (as `claude_code`'s npm mode asks for
`nodejs`).

All the moved roles use only `ansible.builtin`, so `galaxy.yml` has no
dependencies. A grep of the moved roles found no host names, IPs, tailnet
names or email addresses. Phase 2 repeats that check on the imported
files.

The roles that stay and use a moved role change to the full name:
`tailscale` (`import_role: release_install`) and `argocd_bootstrap` (meta
dependency on `helm`).

### Generic defaults

Every role's defaults are as generic as possible. The collection holds only
two opinions:

- **No sudo**, where the tool allows it: install per user, under `$HOME`.
- **Telemetry explicitly off**: each role sets the tool's opt-out switches
  in `<role>_privacy_env` (or a setting such as `go_telemetry`), and
  Molecule's verify checks it.

Anything else that is a preference (extra packages, plugins, personal
files, helper scripts) defaults to empty, and homelab sets it in
`inventory/group_vars/all/vars.yml`. Phase 1 makes these changes in
homelab, before the import:

| Role | Personal today | In the collection | Homelab keeps it with |
|------|----------------|-------------------|-----------------------|
| `claude_code` | Writes your global `~/.claude/CLAUDE.md` (`templates/CLAUDE.md.j2`); telemetry on | No CLAUDE.md: template and task removed; telemetry off (below) | A homelab role `claude_md` that writes the file, after `claude_code` in the group playbooks; `claude_code_privacy_env: {}` |
| `gh` | `gh_extensions: [nektos/gh-act]` | `[]` | `gh_extensions: [nektos/gh-act]` |
| `nodejs` | `nodejs_npm_packages: ["@devcontainers/cli"]` | `[]` | the same list |
| `ansible_core` | `ansible_core_with: [argcomplete]` | `[]` | the same list |
| `molecule` | `molecule_with: ["molecule-plugins[docker]"]` | `[]` | the same list |
| `bws` | Installs `bws_upsert_secret.sh`, and exports `BWS_ACCESS_TOKEN` from the keychain or a file that homelab's `store-bws-token.yml` fills | Installs `bws` only | A homelab role `bws_helpers` with the script, the `bws.sh` token export, and `bws_keychain_service` / `bws_token_file` |

Kept as they are, because a tool needs some default to work: versions
(`nodejs_versions: [lts/*]`, `python_version`), paths under `$HOME`, and
the service roles' local-only, off-by-default settings (`orca_service`,
`t3code_service`, `orca_bind: 127.0.0.1`).

A Molecule scenario must pass with the defaults alone, so the `gh` and
`nodejs` scenarios keep setting their own test values in `converge.yml`.

### `claude_code`: telemetry off by default

The collection follows its own rule, telemetry off. In phase 1,
`roles/claude_code/defaults/main.yml` becomes:

```yaml
# Written to the env of ~/.claude/settings.json, read on every run.
# DISABLE_TELEMETRY also turns off feature flags, so Remote Control can
# become unavailable. Set {} to leave telemetry on.
claude_code_privacy_env:
  DISABLE_TELEMETRY: "1"
  DISABLE_ERROR_REPORTING: "1"
```

Homelab keeps telemetry on by overriding it in `group_vars`. The role
only adds keys to `settings.json` and never removes them, so the override
has to land in the same PR as the new default (phase 1): one run with the
default would leave the `DISABLE_*` keys behind, and `{}` wouldn't take
them out.

### The shell contract

Roles that need more than a `~/.local/bin` link (`go`, `nodejs`, `pnpm`,
`bws`) write `~/.config/shell.d/<role>.sh`, and expect the user's `.bashrc`
to put `~/.local/bin` on PATH and source `~/.config/shell.d/*.sh`. In
homelab the `shell` role does that. The collection doesn't ship `shell`.
Its README documents the contract (the three lines in phase 3), and its
Molecule `prepare.yml` writes exactly those lines, so the tests check the
contract and not the homelab's `shell` role.

## Phases

Phases 1 to 6 are sub-issues of #65, each one session and one PR. Start
each in a fresh session from `/workspace` with "work on #N": the session
reads "Options" (the decisions) and its own phase, nothing else. Phase 0
is a by-hand checklist in #65.

PRs in user_devtools (phases 2 to 5) close their homelab issue with
`Closes alextio/my-homelab#N`. That repo has no `pr-body` check, so write
it by hand. Phase 6's PR also says `Closes #65` and deletes this note.

| Phase | Issue | Where | Result | Needs |
|-------|-------|-------|--------|-------|
| 0. Accounts | #65 | by hand | Galaxy namespace and token, 2FA, clone location chosen | — |
| 1. Generic defaults | #75 | homelab PR | The moving roles have only generic defaults; your preferences live in `group_vars` and two new homelab roles | — |
| 2. Import | #70 | new repo, `main` | `alextio/user_devtools` with one commit of the roles | 1 merged |
| 3. Collection layout | #71 | `scaffold` branch | FQCNs, metadata, Molecule adapted, `pnpm` scenario, README | 2 |
| 4. Tooling and CI | #72 | `scaffold` → PR | Lint, CI, `AGENTS.md`; the scaffold PR is green | 3 |
| 5. Releases | #73 | user_devtools PR + settings | 0.1.0 on Galaxy | 0, 4 merged |
| 6. Switch homelab | #74 | homelab PR | Homelab uses the Galaxy release; moved roles deleted | 5 |

Phase 1 goes first, in homelab, so that the import copies roles that are
already generic, and so the switch in phase 6 changes no host: the
preferences are in `group_vars` before any role comes from Galaxy.

### Phase 0: accounts

1. Sign in to <https://galaxy.ansible.com> with GitHub, and check that the
   namespace `alextio` exists and belongs to you.
2. Galaxy → Collections → API token → create one. Don't save it to a file
   in any repo. It goes into a GitHub environment secret in phase 5.
3. Make sure 2FA is on for the GitHub account.
4. Decide where the clone lives in the dev container (open questions).
   The phases assume `~/src/ansible_collections/alextio/user_devtools`.

### Phase 1: generic defaults

A homelab PR, branched off `main`, in `02-ansible-rewrite/`. It applies
"Generic defaults" to the roles while they are still here.

1. **`claude_code`**: telemetry off by default (the YAML in
   "`claude_code`: telemetry off by default"); remove the CLAUDE.md task
   and template; update `meta/argument_specs.yml`; add a verify check that
   `~/.claude/settings.json` has `DISABLE_TELEMETRY` set.
2. **New role `claude_md`**: creates `~/.claude` and writes the global
   `CLAUDE.md` from the template moved out of `claude_code`. Meta,
   argument specs and a Molecule scenario (verify: the file exists). Add
   `{role: claude_md, tags: [claude_md]}` after `claude_code` in
   `playbooks/dev_servers.yml` and `playbooks/workstations.yml`.
3. **`bws`**: keep only the install. **New role `bws_helpers`**: the
   `bws_upsert_secret.sh` copy, the `shell.d/bws.sh` token export, and
   `bws_keychain_service` / `bws_token_file` in its defaults; meta
   dependency on `bws`; a Molecule scenario. `store-bws-token.yml` reads
   `../roles/bws/defaults/main.yml` in `vars_files`: point it at
   `bws_helpers`. Add `bws_helpers` wherever the playbooks list `bws`.
4. **`gh`, `nodejs`, `ansible_core`, `molecule`**: set the defaults in the
   "Generic defaults" table to `[]`, with the argument spec descriptions to
   match.
5. **`inventory/group_vars/all/vars.yml`** (new; the roles run in
   `workstations` and `dev_servers`, and `all` covers both):

   ```yaml
   # Preferences on top of the tool roles' generic defaults.
   # Telemetry stays on for Claude Code, by choice; the role turns it off.
   claude_code_privacy_env: {}
   gh_extensions: [nektos/gh-act]
   nodejs_npm_packages: ["@devcontainers/cli"]
   ansible_core_with: [argcomplete]
   molecule_with: ["molecule-plugins[docker]"]
   ```

   It has to be in the same PR as step 1 (see "`claude_code`: telemetry
   off by default").
6. **Docs**: `02-ansible-rewrite/CLAUDE.md`: the "Telemetry off" rule's
   Claude Code exception now says it's set in `group_vars`; add the
   generic-defaults rule (only two opinions in a tool role's defaults);
   the "No scenario" line names `pnpm` until phase 3 adds one.
7. **Verify**: `just lint`; `ansible-inventory --host homelab-devcontainer
   --yaml | grep -A2 -E 'claude_code_privacy_env|gh_extensions'`; and
   `just check <playbook> <host>` for `dev_servers` and `workstations`,
   pasted in the PR. Expect only the new roles' tasks as changes, and no
   change to `settings.json`, `CLAUDE.md` or `bws.sh` content.

### Phase 2: import

Run outside `/workspace`. Needs phase 1 merged, so `origin/main` has the
generic roles.

```sh
gh repo create alextio/user_devtools --public \
  --description "Ansible collection: install developer tools per user, without sudo, from pinned and checksummed releases"
mkdir -p ~/src/ansible_collections/alextio
```

Then the merge settings, as in homelab's `.github/settings/repo.json`:
only collaborators can open a PR (the repo is public), squash merge only
with the PR title and body as the commit, and auto-merge allowed for
orchestrated runs (`docs/agents/orchestrating.md`):

```sh
gh api --method PATCH repos/alextio/user_devtools --input - <<'JSON'
{
  "allow_squash_merge": true,
  "allow_merge_commit": false,
  "allow_rebase_merge": false,
  "squash_merge_commit_title": "PR_TITLE",
  "squash_merge_commit_message": "PR_BODY",
  "delete_branch_on_merge": true,
  "pull_request_creation_policy": "collaborators_only",
  "allow_auto_merge": true
}
JSON
```

The new repo starts with one commit. Homelab's history stays private, and
only the files as they are on homelab's `main` are scanned and published.
`git archive` takes committed files only, so nothing local (`.ansible/`,
untracked files) comes along. The arrays work in zsh and bash.

```sh
dest=~/src/ansible_collections/alextio/user_devtools
mkdir -p "$dest"
git -C /workspace fetch origin main

roles=(release_install argocd_cli bws gh go helm just k9s kind kubectl orca pnpm tofu uv
       nodejs python pre_commit ansible_core ansible_lint molecule pi t3code claude_code)
files=(molecule/base.yml molecule/prepare.yml molecule/requirements.yml
       scripts/bump-release.sh .ansible-lint .yamllint)

git -C /workspace archive origin/main \
    "${roles[@]/#/02-ansible-rewrite/roles/}" \
    "${files[@]/#/02-ansible-rewrite/}" \
  | tar -x -C "$dest" --strip-components=1
git -C /workspace rev-parse origin/main   # note it for the commit message
```

Before the first commit, scan the files. The repo is public and Galaxy
keeps every release, so anything that slips through can't be taken back:

```sh
gitleaks dir "$dest"
grep -rnE '192\.168\.|10\.[0-9]+\.[0-9]+\.|100\.[0-9]+\.[0-9]+\.|ts\.net|coder-1|@gmail' "$dest" || echo clean
```

Then commit, push it as `main` (the repo is empty and has no rules yet),
and start a branch for the rest:

```sh
cd "$dest"
git init -b main
git add -A
git commit -m "feat: import the tool roles from my-homelab" \
  -m "Copied from my-homelab 02-ansible-rewrite at <sha>, without history."
git remote add origin git@github.com:alextio/user_devtools.git
git push -u origin main   # upstream becomes origin/main
git switch -c scaffold origin/main
```

Done when `main` is pushed and `scaffold` exists. The phase has no PR:
comment the import SHA on its issue and ask the user to close it.

### Phase 3: collection layout

On the `scaffold` branch.


Commits on `scaffold` in the user_devtools clone. Run Molecule only in CI
(phase 4); here, check with `ansible-galaxy collection build` and
`ansible-lint` if they're installed.

#### 1. Collection metadata

`galaxy.yml`:

```yaml
---
namespace: alextio
name: user_devtools
version: 0.1.0  # x-release-please-version
readme: README.md
authors:
  - alextio (https://github.com/alextio)
description: >-
  Install developer tools for one user, without sudo, from pinned and
  checksum-verified release files.
license:
  - MIT
tags: [tools, development, linux, macos, kubernetes]
dependencies: {}
repository: https://github.com/alextio/user_devtools
issues: https://github.com/alextio/user_devtools/issues
build_ignore:
  - .ansible
  - .github
  - "*.tar.gz"
  - .pre-commit-config.yaml
  - .release-please-manifest.json
  - release-please-config.json
  - justfile
  - scripts
  - molecule
  - roles/*/molecule
  - AGENTS.md
  - CLAUDE.md
```

`meta/runtime.yml`:

```yaml
---
requires_ansible: ">=2.17.0"
```

Also add `LICENSE` (the MIT text, `Copyright (c) 2026 alextio`), an empty `CHANGELOG.md` (release-please fills it in),
and `.gitignore` with `.ansible/` and `*.tar.gz`.

#### 2. Rewrite role references to full names

Inside a collection, roles refer to each other by full name.

```sh
moved="release_install|argocd_cli|bws|gh|go|helm|just|k9s|kind|kubectl|orca|pnpm|tofu|uv|nodejs|python|pre_commit|ansible_core|ansible_lint|molecule|pi|t3code|claude_code"
grep -rlE "^\s*(- )?(role|name): ($moved)\s*$|role: ($moved)\}" roles \
  | xargs sed -i -E \
      -e "s/^(\s*(- )?(role|name): )($moved)\s*$/\1alextio.user_devtools.\4/" \
      -e "s/role: ($moved)\}/role: alextio.user_devtools.\1}/"
git diff --stat
```

Check the diff by hand. The pattern only matches a whole line
`name: <role>` or `role: <role>`, so `release_install_name: helm` stays as
it is, but a task literally named after a role would change too. This
covers:

- `import_role: name: release_install` in the tool roles,
- `dependencies: - role: uv` / `nodejs` in `meta/main.yml`,
- `roles: - role: <tool>` in each `molecule/default/converge.yml`.

In every `meta/main.yml`, remove `galaxy_info` (a collection's
`galaxy.yml` replaces it, and with it the roles' `license: proprietary`)
and keep `dependencies`. `meta/argument_specs.yml` stays: Galaxy shows it
as the role's documentation.

#### 3. Molecule

Keep the layout (`molecule/base.yml` at the root, `roles/<role>/molecule/default/`),
so the relative paths in the scenarios still work.

`molecule/base.yml`: replace the `provisioner.env` block.

```yaml
  env:
    # The repo is checked out at <parent>/ansible_collections/alextio/user_devtools,
    # so <parent> is a collections root and FQCNs resolve to this checkout.
    # .ansible/collections holds molecule/requirements.yml (community.docker).
    ANSIBLE_COLLECTIONS_PATH: ${MOLECULE_PROJECT_DIRECTORY}/../../../../..:${MOLECULE_PROJECT_DIRECTORY}/../../.ansible/collections
```

Remove `ANSIBLE_ROLES_PATH`.

`molecule/prepare.yml`: replace the second play (`roles: - role: shell`)
with the shell contract:

```yaml
- name: Set up the test user's shell (the contract in README.md)
  hosts: all
  become: true
  become_user: tester
  tasks:
    - name: Write a minimal .bashrc
      ansible.builtin.copy:
        dest: /home/tester/.bashrc
        mode: "0644"
        content: |
          [ -f /usr/share/bash-completion/bash_completion ] && . /usr/share/bash-completion/bash_completion
          export PATH="$HOME/.local/bin:$PATH"
          for f in ~/.config/shell.d/*.sh; do [ -r "$f" ] && . "$f"; done; unset f
```

#### 4. A scenario for `pnpm`

`pnpm` never had one. Add `roles/pnpm/molecule/default/` with the usual
three files, copied from `go` (which also writes a `shell.d` file):

- `converge.yml`: `role: alextio.user_devtools.pnpm`.
- `verify.yml`: `bash -ic 'command -v pnpm'`; `$PNPM_HOME/bin` is on PATH
  in an interactive shell (as `go` checks `~/go/bin`, with
  `expand_argument_vars: false`); and `pnpm add -g cowsay` followed by
  `bash -ic 'command -v cowsay'`, so a global package's command is
  reachable. The `pnpm add` goes in verify, not converge, because it's a
  test step, and idempotence doesn't rerun verify.

#### 5. README

A "Shell setup" section with the three lines from `prepare.yml`, a table
of roles, an example playbook that picks a few roles, the two opinions
from "Generic defaults", and the platforms (Debian 13, Ubuntu 24.04,
macOS; x86_64 and aarch64).

### Phase 4: tooling and CI

On the `scaffold` branch, ending with its PR.


#### 1. Tooling

- **`.ansible-lint` and `.yamllint`**: imported in phase 2. Keep the
  production profile with no ignore file. Remove the vault entries
  (`.vault_pass`, `inventory/**/vault.yml`): this repo has no vault.
- **`.pre-commit-config.yaml`**: yamllint, ansible-lint, gitleaks,
  `detect-private-key`, and a Conventional Commits `commit-msg` check (copy
  `ci/check-commit-msg.sh` from homelab). release-please reads the squash
  commit titles, so the format matters here.
- **`justfile`**:

  ```just
  default:
      @just --list
  deps:
      ansible-galaxy collection install -r molecule/requirements.yml -p .ansible/collections
  lint:
      yamllint --strict .
      ansible-lint
  molecule role scenario="default":
      cd roles/{{role}} && molecule -c ../../molecule/base.yml test -s {{scenario}}
  bump role version="" prefix="":
      scripts/bump-release.sh {{role}} {{version}} {{prefix}}
  build:
      ansible-galaxy collection build --force
  ```

- **`scripts/bump-release.sh`**: it `cd`s to its
  parent and use `roles/<role>/…`, so they work unchanged. Check the
  comments that mention `02-ansible-rewrite`.
- **`AGENTS.md`** (and `CLAUDE.md` with `@AGENTS.md`): "Generic defaults"
  as a rule (only two opinions: no sudo where possible, telemetry
  explicitly off; every other preference defaults to empty), the role rules and
  the "Add a tool role" recipe from `02-ansible-rewrite/CLAUDE.md` (PATH,
  telemetry off, pinned and checksummed downloads, variable prefixes,
  check mode on a fresh host), plus "use full names for this collection's
  roles", and homelab's session rules: one session per issue
  (`docs/agents/issue-sessions.md`), with this repo's issues in place of
  homelab's.

#### 2. CI: `.github/workflows/ci.yml`

On pull requests and pushes to `main`. Every job checks the repo out at
`ansible_collections/alextio/user_devtools`, so full names resolve:

```yaml
- uses: actions/checkout@v4
  with:
    path: ansible_collections/alextio/user_devtools
```

Jobs, with `working-directory: ansible_collections/alextio/user_devtools`:

- **lint**: install ansible-core 2.22.1, ansible-lint 26.11.1 and yamllint
  1.38.0 with `uv tool install` (the homelab pins), then `yamllint --strict .`
  and `ansible-lint`.
- **gitleaks**: copy homelab's `gitleaks.yml`.
- **build**: `ansible-galaxy collection build`. Optionally, run the Galaxy
  importer on the tarball (`uv tool run galaxy-importer`) to see its
  warnings before a release does.
- **molecule**: a matrix over `roles/*/molecule/*/molecule.yml`, with the
  same Molecule install and `molecule … test` command as homelab's
  `ansible-rewrite.yml`. Install `molecule/requirements.yml` with
  `-p .ansible/collections` (as `just deps` does), the path `base.yml`
  names. Start by running every scenario on every PR (about
  20 parallel jobs). Copy homelab's `ci/molecule-matrix.sh` if that gets
  slow.
- **molecule-ok**: `needs: molecule`, `if: always()`, and fails unless
  `needs.molecule.result == 'success'`. The matrix jobs are named per
  scenario, so this one job is what the ruleset requires.

Copy `pr-title.yml` from homelab, so squash commits are Conventional
Commits.

#### 3. Ruleset on `main`

Before the scaffold PR, so that auto-merge has required checks to wait
for (without them, GitHub merges at once). Changes only through a PR,
squash merge only, no deletion or force-push, and required checks
`lint`, `gitleaks`, `build`, `molecule-ok` and `pr-title`
(`integration_id` 15368, GitHub Actions). Start from homelab's
`.github/settings/rulesets/main.json` with those checks, and create it
with `gh api --method POST repos/alextio/user_devtools/rulesets`.

#### 4. Open the scaffold PR

Push `scaffold` (`git push -u origin scaffold`), open the PR, and fix CI
until it's green, `molecule pnpm default` included. In an orchestrated
run the orchestrator turns on auto-merge; otherwise the user merges.

### Phase 5: releases

Needs phase 0's token and the scaffold PR merged.

#### 1. release-please and Galaxy

`release-please-config.json`:

```json
{
  "packages": {
    ".": {
      "release-type": "simple",
      "bump-minor-pre-major": true,
      "extra-files": [{ "type": "generic", "path": "galaxy.yml" }]
    }
  }
}
```

`.release-please-manifest.json`: `{ ".": "0.1.0" }`

`.github/workflows/release.yml`:

```yaml
name: release
on:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  release-please:
    runs-on: ubuntu-latest
    permissions:
      contents: write
      pull-requests: write
    outputs:
      created: ${{ steps.rp.outputs.release_created }}
      tag: ${{ steps.rp.outputs.tag_name }}
    steps:
      - id: rp
        uses: googleapis/release-please-action@v4

  # A tag made with GITHUB_TOKEN doesn't start other workflows, so
  # publishing runs here and not on `push: tags`.
  publish:
    needs: release-please
    if: needs.release-please.outputs.created == 'true'
    runs-on: ubuntu-latest
    environment: galaxy
    permissions:
      contents: write
    env:
      TAG: ${{ needs.release-please.outputs.tag }}
    steps:
      - uses: actions/checkout@v4
        with:
          ref: ${{ needs.release-please.outputs.tag }}
      - uses: astral-sh/setup-uv@v6
      - run: uv tool install --python 3.13 ansible-core==2.22.1
      - run: ansible-galaxy collection build
      - name: publish to Galaxy
        env:
          GALAXY_TOKEN: ${{ secrets.GALAXY_API_KEY }}
        run: ansible-galaxy collection publish alextio-user_devtools-*.tar.gz --token "$GALAXY_TOKEN"
      - name: attach the tarball to the GitHub release
        env:
          GH_TOKEN: ${{ github.token }}
        run: gh release upload "$TAG" alextio-user_devtools-*.tar.gz
```

Releasing then works like this: merge PRs to `main`, and release-please
keeps a release PR open with the next version and the changelog. Merging
that PR tags `vX.Y.Z` and publishes it. Before 1.0, `feat` bumps the minor
version and `fix` bumps the patch.

#### 2. Repo settings (by hand, or `.github/settings/` as in homelab)

The ruleset on `main` already exists (phase 4).

- **Ruleset on tags `v*`**: no updates and no deletions, with only the
  release workflow (GitHub Actions) allowed to create them.
- **Environment `galaxy`**: deployments only from `main`, holding the
  secret `GALAXY_API_KEY`.
- **Actions → General**: allow GitHub Actions to create pull requests
  (release-please needs this).

#### 3. First release

1. Merge the PR with step 1 (the user, or auto-merge in an orchestrated
   run).
2. release-please opens "chore(main): release 0.1.0". The user merges
   it: merging publishes, and a version can't be re-published.
3. Check: the Galaxy page shows the roles and their argument specs, and
   `ansible-galaxy collection install alextio.user_devtools:0.1.0 -p /tmp/udt`
   installs.

### Phase 6: switch homelab

One homelab PR, after 0.1.0 is on Galaxy.

1. **`requirements.yml`**: pin the Galaxy release. Homelab only ever pins a
   released version from Galaxy, never a git SHA or branch.

   ```yaml
   collections:
     - name: alextio.user_devtools
       version: 0.1.0
   ```

2. **Group playbooks**: change moved roles to full names, keeping the tags
   (`{role: alextio.user_devtools.helm, tags: [helm]}`). Use the sed from
   phase 3, step 2, on `playbooks/*.yml`.
3. **`playbooks/install.yml`**: add `collections: [alextio.user_devtools]`
   to the play, so `just install helm,kind` still finds roles by their
   short names. Update its header comment.
4. **Roles that stay**: `tailscale/tasks/userspace.yml` →
   `name: alextio.user_devtools.release_install`, and
   `argocd_bootstrap/meta/main.yml` → `role: alextio.user_devtools.helm`.
5. **Delete** the moved folders from `roles/`.
6. **CI (`ansible-rewrite.yml`)**: the molecule job installs
   `requirements.yml` without `-p`, while `molecule/base.yml` sets
   `ANSIBLE_COLLECTIONS_PATH` to `.ansible/collections`. If `tailscale`'s
   scenario can't find `alextio.user_devtools`, install with
   `-p .ansible/collections`. In
   `ci/molecule-matrix.sh`, treat a `requirements.yml` change as affecting
   every scenario, so a collection bump retests the roles that use it.
7. **`justfile`**: add a recipe that runs any recipe against the local
   checkout:

   ```just
   # Run a recipe with the local user_devtools checkout: just dev check dev_servers coder-1 helm
   dev *args:
       ANSIBLE_COLLECTIONS_PATH={{env("USER_DEVTOOLS_ROOT", home_directory() / "src")}}:.ansible/collections just {{args}}
   ```

   To see which copy wins:
   `ANSIBLE_COLLECTIONS_PATH=~/src:.ansible/collections ansible-galaxy collection list alextio.user_devtools`.
8. **`scripts/bump-release.sh`** stays, for `tailscale` and `podman_docker`.
9. **Docs**: `02-ansible-rewrite/CLAUDE.md` (layout, the "Add a tool role"
   recipe now points to user_devtools, the `just dev` recipe), the README
   role table, and a line in `ansible-rewrite.md` under "All roles
   top-level" pointing here.
10. **Verify** before merging: `just deps`, `just lint`, and
    `just check <group playbook> <host>` for each group, with the output
    pasted in the PR. Phase 1 already moved your preferences to
    `group_vars`, so the check should show no changes at all.

## Day-to-day loop

1. **Edit** in `~/src/ansible_collections/alextio/user_devtools` and try it
   with `just dev check …` / `just dev run …` from homelab. This runs the
   local code right away.
2. **PR in user_devtools** and merge.
3. **Release**: merge the release PR. Homelab can only use a change once
   it's on Galaxy; until then it runs only locally, through `just dev`.
4. **Bump**: edit the version in homelab's `requirements.yml` (a PR), then
   `just deps`.

## Security

- **Supply chain for other people.** Users trust this collection's
  checksums to make downloads safe. With the Galaxy token or push access
  to `main`, an attacker could publish a release with a malicious URL and
  a matching checksum. Anyone with an open version range would install it,
  and so would homelab after a bump. Mitigations: the token lives
  only in the `galaxy` environment, limited to `main`; publishing only
  from CI; 2FA; `main` changes only through reviewed PRs; tag rules. Check
  the URL in a checksum-bump PR, not just the checksum.
- **The Galaxy token** can publish any version under `alextio`. It isn't
  stored anywhere else. If it leaks, revoke it on Galaxy and publish a
  fixed patch version. Galaxy can deprecate a collection, but users who
  already installed a version keep it.
- **Published content is permanent.** Released versions can't be changed
  or fully taken back, so the file scan (phase 2) and the grep before
  each release matter. CI's gitleaks job covers later changes.
- **The local override** runs uncommitted code against real hosts. Use
  `just dev check` before `just dev run`. The override only applies inside
  `just dev`, so it can't stay on by accident.
- **Homelab exposure doesn't change.** No new services, ports or
  credentials on the hosts. The roles that know about the homelab stay
  private.

## Open questions

- **Where the clone lives in the dev container.** `~/src` inside the
  container doesn't survive a rebuild. Options: a bind mount from the host
  in `.devcontainer/devcontainer.json`, or a path next to `/workspace`.
  `USER_DEVTOOLS_ROOT` makes `just dev` follow either.
- **Release PR checks.** release-please opens its PR with `GITHUB_TOKEN`,
  so no CI runs on it. That's fine if `lint` and `build` aren't required
  on it. Otherwise release-please needs a GitHub App or fine-grained
  token.
- **0.x or 1.0.** Start at 0.1.0 while variable names may still change, and
  release 1.0.0 once they've settled.
