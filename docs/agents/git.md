# Git: worktrees, checks and merging

What is specific to this repo. Commit messages, git commands, issues, PRs
and sessions follow the shared rules and the `ship-a-change` skill (see
the root [AGENTS.md](../../AGENTS.md)).

## Worktrees

Each issue gets a worktree next to this checkout. Create it, then switch
to it with `EnterWorktree` and that `path` (with a `name` it picks its
own branch name):

```sh
git worktree add ../my-homelab-<N> -b <type>/<N>-<slug> origin/main
```

Three of the Claude Code hooks from
[my-agent-rules](https://github.com/alextio/my-agent-rules#hooks) help
with this. They are installed on each machine, not in this repo:

- `main-branch` fast-forwards `main` in the root checkout when a session
  starts there and it is clean. Otherwise it only warns.
- `root-on-main` blocks creating or switching branches in the root
  checkout.
- `issue-scope` reads the issue number from a worktree's branch name and
  repeats it on every prompt. It follows the session's current directory,
  so it needs `EnterWorktree`.

## Checks

- **On commit:** the fast hooks in `.pre-commit-config.yaml`, which cover
  every directory. `commit-msg` checks the summary line
  (`ci/check-commit-msg.sh`) but not the imperative mood, and rejects AI
  attribution.
- **On push:** the slow checks, only when the push changes their
  directory: ansible-lint and the playbook syntax check for 02; the
  render, kubeconform and repo rules for 03. CI runs them too, but they
  aren't required on `main` (#36), so the push hook is the gate. To run
  them without pushing: `pre-commit run --hook-stage pre-push --all-files`.
- **In CI:** `pr-title`, `pr-body` and `gitleaks` are required.
  `ansible.yml` and `k8s.yml` only run when their directory changes.
  `pr-body` wants a `Closes #N`, `Part of #N` or `No issue: <why>` line.

The dev container installs the hooks. Elsewhere, run `pre-commit install`
once. Copy the sections of `.github/pull_request_template.md` into the PR
body; its Verified comment says what to paste for each directory.

`main` is protected by the settings in
[.github/settings/](../../.github/settings/).

## Merging

**You may merge your own PRs in this repo** once all checks pass, not
only the required ones, as the `ship-a-change` skill says. The user
merges:

- PRs that touch `03-argocd-kubernetes/`, because Argo CD syncs `main` and
  merging deploys, unless `impact` passed on the head commit.
- PRs that change that check: `.github/workflows/k8s.yml` and
  `03-argocd-kubernetes/ci/`.

`impact` fails when a PR changes resource requests or limits, replicas,
PVC sizes, workloads, CronJob schedules, or security settings
(privileged, hostPath, host namespaces, capabilities, RBAC,
NetworkPolicy, LoadBalancer Services, routes). It comments what changed,
and turns auto-merge off, so a later push can't deploy a change it flags.

The shared `merge-gate` hook denies those merges. It reads
[.github/agent-merge.json](../../.github/agent-merge.json) from `main`,
and only the user merges a PR that changes that file. It looks at the PR
at that moment: to push a fix afterwards, turn auto-merge off first.
