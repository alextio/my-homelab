# Submodules to plain directories

What started as "copy two repos into this one" kept running into files that
only work at a repo's root. Git, GitHub Actions, pre-commit and Argo CD each
read their config from there, and Argo CD reads every source path relative to
it. So most of the work wasn't the copy. It was moving config up a level
without changing what the cluster runs.

## What we set out to do

`02-ansible` (`alextio/my-ansible-playbooks`) and `03-argocd-kubernetes`
(`alextio/my-homelab-k8s`) were git **submodules**: separate repos, each
recorded here as a pointer (a "gitlink") to one of its commits. Every change
took two PRs, one in the submodule and then a pointer bump here, with a
pre-push hook to check the pointer was on the submodule's `main`. CI, hooks
and PR templates existed three times over.

The goal: one repo, with `02-ansible/` and `03-argocd-kubernetes/` as plain
directories, and CI, hooks and Argo CD all still working. The constraint:
Argo CD auto-syncs `main` with `prune: true`, so a wrong path could delete
every app in the cluster.

## Where we ended up

- `02-ansible/` and `03-argocd-kubernetes/` are plain directories in
  `alextio/my-homelab`, copied from each repo's `main`
  (`my-ansible-playbooks@2fd4b9b`, `my-homelab-k8s@2e4654a`) without their
  history.
- CI lives at the root (`.github/workflows/`):
  - `ansible.yml` (lint, vault) and `k8s.yml` (validate, diff) run only when
    their directory changes.
  - `gitleaks.yml` scans the whole repo on every PR.
  - `pr-title.yml` checks the PR title.
- One root `.pre-commit-config.yaml` holds every hook, scoped with `files:`.
  - Fast hooks run on commit.
  - The checks CI runs for 02 and 03 run on `git push` (PR #12, open at the
    time of writing).
  - CI and the push hooks call the same two scripts:
    `02-ansible/scripts/syntax-check.sh` and
    `03-argocd-kubernetes/ci/validate.sh`.
- No CI check is required on `main`. The pre-push hook is the gate, which is
  fine while one person opens PRs.
- Argo CD's root app and all 33 sources that point at our own repo now read
  `alextio/my-homelab`, with paths under `03-argocd-kubernetes/`. All 21
  apps are Healthy.
- The old checkouts, with their uncommitted work, sit in `forks/` (ignored
  by Git).
- The two old repos are not archived yet.

## Gotchas

### 1. Argo CD paths are relative to the repo root, and `prune` is on

Every Argo CD source that points at our own repo names a `path:`, and Helm
value files are referenced as `$values/apps/...`, where `$values` is the
repo root. After the move, all of them needed a `03-argocd-kubernetes/`
prefix:

- 16 `path:` entries for apps
- the root app's `path: manifests`
- 16 `$values/...` value files
- 33 `repoURL`s

The danger is the order of steps. If the root app had been pointed at
`my-homelab` before the PR merged, it would have rendered nothing from
`main`. With `prune: true`, Argo CD would then have deleted every child app.
We came close: the first `argocd app set root` was typed before the PR
existed (it failed for an unrelated reason, gotcha 9). The safe order is:

1. Merge.
2. Turn off auto-sync.
3. Apply the new `app-of-apps.yaml`.
4. Run `argocd app diff`.
5. Sync.

Merging alone changes nothing, because the live root app keeps reading the
old repo until it is re-applied.

To prove the change didn't alter what gets deployed, we rendered all 20
Applications before and after, using `ci/render.py`. The 521 resources they
produce were identical. Only the Applications themselves changed, in
`repoURL` and paths.

### 2. GitHub and pre-commit only read config at the repo root

- **A nested `.github/` is ignored.** `02-ansible/.github/workflows/ci.yml`
  and its 03 twin would have silently stopped running. They moved to the
  root and gained `paths:` filters and `defaults.run.working-directory`.
  gitleaks moved to its own workflow with no filter, because a secret can
  land anywhere.
- **pre-commit only reads the root `.pre-commit-config.yaml`.** The nested
  configs' hooks moved up, each scoped to its directory. Hooks that need
  their own directory (ansible-lint reads `ansible.cfg` relative to the
  current directory) `cd` into it first.
- **Scripts that assumed they were the repo root broke.** `ci/render.py`
  defaulted the repo root to its parent directory, and `ci/diff.sh` used
  `git rev-parse --show-toplevel` to find `ci/render.py`. Both now treat the
  merged repo's root as Argo CD's repo root.

### 3. Removing a submodule takes more than deleting `.gitmodules`

- **The gitlink lives in the index, not in `.gitmodules`.** Deleting
  `.gitmodules` and renaming the directory leaves the submodule entry
  staged. It needs `git rm --cached <path>`.
- **A fresh clone has its own `.git`.** If you `git add` a directory that
  contains a `.git`, Git records it as an embedded repo, which is a submodule
  again. The clones' `.git` directories were deleted before staging.
- **Submodule metadata uses relative paths.**
  - `02-ansible/.git` was a one-line file, `gitdir: ../.git/modules/02-ansible`.
    Moving the checkout into `forks/` broke it.
  - The module's config also set `core.worktree = ../../../02-ansible`,
    which would have aimed Git commands run in the backup at the new copy.
  - 03's own `.git/config` had the same `core.worktree`.

  The fix was to move the module's Git directory into the backup and unset
  `core.worktree`, so each backup is a standalone repo.

### 4. Squash-merge would flatten any imported history

The first plan rewrote each repo's history into its subdirectory with
`git filter-repo` and merged it in with `--allow-unrelated-histories`. But
`my-homelab` only allows squash merges, so the PR would land as one commit
and the history would be lost anyway. It would have needed merge commits
turned on for that one PR. The user didn't need the history, so we copied
the files instead. The old repos keep their history, and the import commit
records the two source commits.

### 5. The hooks weren't installed in this checkout

The first attempt at the import commit ran no hooks at all.
`/workspace/.git/hooks` had none, because hooks are never cloned (for
security) and `pre-commit install` hadn't been run here. We only noticed
when the merged hooks were tested by hand. That commit was undone, the
missing pieces were added, and the hooks were installed before recommitting.

### 6. ansible-lint fails only with the real vault password

CI gives Ansible a dummy vault password, so encrypted files stay opaque.
Locally, with the real `.vault_pass` copied from the old checkout,
ansible-lint decrypts `group_vars/k3s_server/vault.yml` and flags
`external-secrets__bitwarden-access-token` under `var-naming[pattern]`. The
name is hyphenated on purpose: `playbooks/k3s-argocd/secrets.yaml` turns
`<namespace>__<secret-name>` variables into Kubernetes Secrets, and
Kubernetes names use hyphens. The finding is baselined in
`02-ansible/.ansible-lint-ignore` with that reason.

### 7. Path-filtered workflows can't be required checks

GitHub waits forever for a required check from a workflow that a `paths:`
filter skipped. A PR that touched only `01-opentofu/` would never merge.
Requiring `lint` or `validate` would mean replacing the workflow-level
filters with a job that detects changes, plus `if:` on the real jobs (a
skipped job counts as passing). Since one person opens every PR, we put the
same checks in the pre-push hook instead (PR #12).

**Security consequence:** the gate can be skipped with `git push
--no-verify`, and a PR with red CI can still be merged. CI still runs on
every PR, so it's visible, just not enforced.

### Smaller ones

- **The 03 render hook needed pyyaml**, which the dev container's `python3`
  doesn't have. It runs under `uv run --with pyyaml` now.
- **The whitespace fixers had never run on 02 or 03.** They touched 31
  files (final newlines and trailing whitespace). A re-render confirmed the
  cluster output didn't change.
- **`pre-commit-hooks` declares its own stages** for the whitespace fixers,
  so they also ran on push until they were pinned to `stages: [pre-commit]`.
- **`ci/diff.sh` needed a base with no 03 in it.** On the import PR, `main`
  had no `03-argocd-kubernetes/`. The script now renders an empty base, so
  that PR's diff showed all 21 files as added.
- **The `argocd` CLI needs a server or `--core`.** `Argo CD server address
  unspecified` means you haven't logged in from this shell. Use `argocd
  login argocd.lan --grpc-web`, or `--core` to go through your kubeconfig.
- **03's `.github/` held a second copy of gitleaks' config**
  (`.gitleaks.toml`). The root's allowlist already covered it, so it was
  deleted.
- **`git config --remove-section submodule.03-argocd-kubernetes`** failed
  with "no such section". That was harmless: 03 had never been initialised
  as a submodule here.
- **`my-ansible-playbooks` PR #2 merged with its emoji title**
  (`2fd4b9b`). It landed before the import, so it's part of 02's starting
  point.

## Key decisions

| Decision | Why |
|---|---|
| Plain directories, not `git subtree` | Nothing will be pulled from or pushed back to the old repos, so subtree's machinery buys nothing. |
| No history import | The user didn't need it. The archived repos keep it, and the import commit names the source commits. Importing it would have needed `git filter-repo` plus a merge-commit merge (gotcha 4). |
| One import commit for both directories | Squash-merge makes one commit of the PR anyway, and splitting it would have needed `.gitmodules` edited mid-way. |
| Copy from fresh clones; keep the old checkouts in `forks/` | The old checkouts held uncommitted work and stashes. Keeping them whole avoided committing or porting that work first. |
| Root workflows with `paths:` and `working-directory`; gitleaks repo-wide | Matches what each directory ran before, without running ansible lint on a k8s change. |
| Switch Argo CD over after merging, with auto-sync off | Merging is then a no-op for the cluster, and `argocd app diff` shows the change before anything syncs (gotcha 1). |
| Keep the whitespace fixes | The render was byte-identical, and one standard for every file is simpler than exclusions. |
| Baseline the vault `var-naming` finding rather than rename the variables | The hyphenated names are the contract with `secrets.yaml` (gotcha 6). |
| No required checks; the checks CI runs gate `git push` instead (PR #12) | One contributor. Required checks would first need the path filters replaced (gotcha 7). Revisit if anyone else opens PRs. |
| Slow hooks on push, fast ones on commit | Commits stay under a second; ansible-lint and the render (about 90 s together) run once per push, and only when their directory changed. |
| CI and hooks call the same scripts | The local gate can't drift from CI. |

## Commits

**`my-homelab` (this repo)**, `767a532..b7ae9f8` on `main`, plus one open PR:

| Commit | What |
|---|---|
| `b7ae9f8` | chore: replace submodules with plain directories (#11). The import, root CI and hooks, Argo CD paths, `render.py`/`diff.sh`, docs. 225 files. |
| `3620959` | chore(pre-commit): run the ci checks on push. PR #12, open. |

**`my-ansible-playbooks`**: no commits from this work. `2fd4b9b` (PR #2,
the `run.sh` `-H/--host` flag) was merged first so it would be in the copy.

**`my-homelab-k8s`**: no commits.

**Uncommitted or outside Git:**

- **Old checkouts:** moved to `forks/02-ansible` and
  `forks/03-argocd-kubernetes`, each made a standalone repo.
- **Undone commit:** an import commit made without hooks (`6409c5e`) was
  undone with `git reset --soft` before it was pushed.
- **`.vault_pass`:** copied from `forks/02-ansible` into `02-ansible/`.
  It's gitignored.
- **Hooks:** `pre-commit install` was run in `/workspace` (pre-commit,
  commit-msg and pre-push).
- **Argo CD switch-over:** done by the user on the cluster. The root app
  now reads `03-argocd-kubernetes/manifests` from `my-homelab`, and child
  syncs finished by 20:32 UTC on 2026-12-03.
- **Leftover submodule config:** `.git/config` still has entries for old
  submodules (`services`, `kubernetes-services` and others), and
  `.git/modules/` still has directories.

## Still to do

- **Merge PR #12** (pre-push checks).
- **Archive the old repos** (`gh repo archive alextio/my-ansible-playbooks`,
  `gh repo archive alextio/my-homelab-k8s`). Argo CD no longer reads either.
  Add a README pointer to `my-homelab` first.
- **Port the WIP from `forks/`.**
  - From `forks/02-ansible`: the Tailscale playbook and the openshell
    provider. The provider's binary list includes a `/Users/ac/...` path.
  - From `forks/03-argocd-kubernetes`: searxng, vpn (gluetun), langfuse, the
    immich PV, the Grafana admin ExternalSecret, the homepage namespace move
    (a live change: Argo CD prunes and recreates), the `bws-upsert-secret`
    skill (goes in the root `.claude/skills/`), and a stash.
  - Leave out `apps/coder/templates/kubernetes/.terraform/`.
  - Then delete `forks/`, `.git/modules/` and the leftover `submodule.*`
    entries in `.git/config`.
- **Seven apps are OutOfSync but Healthy:** adguard-home, argocd, coder,
  dex, immich, kube-prometheus-stack and postgres. Most of the drift is in
  HTTPRoutes, plus immich's StatefulSets, adguard-home's ExternalSecret and
  the CNPG `Cluster`. It wasn't checked whether this predates the switch-over.
  Coder's HTTPRoutes were already known to be OutOfSync.
- **03's README still points at `uth-ansible-playbooks` on Codeberg** for
  the `k3s-argocd` bootstrap. That playbook is now `02-ansible/` in this
  repo.
- **`devcontainer up` hasn't been run** with the changed
  `install-pre-commit.sh`.
- **If anyone else starts opening PRs:** replace the `paths:` filters with
  a job that detects changes, and make `lint`, `vault`, `validate`,
  `gitleaks` and `pr-title` required checks.
