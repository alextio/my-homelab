# Git: commits, branches and pull requests

These rules apply to the whole repo, `02-ansible/` and `03-argocd-kubernetes/` included.

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/), without emoji:

```
<type>(<scope>): <summary>

<optional body>
```

| Type | When to use |
|------|-------------|
| `feat` | New feature |
| `fix` | Bug fix, including security fixes and linter errors |
| `refactor` | Code change that is neither a fix nor a feature |
| `style` | Formatting, whitespace, visual tweaks |
| `docs` | Documentation only |
| `test` | Adding or updating tests |
| `perf` | Performance improvement |
| `ci` | CI/CD changes |
| `chore` | Build process, tooling, dependencies, removing files or dead code |

The `commit-msg` hook in `.pre-commit-config.yaml` (`ci/check-commit-msg.sh`) rejects a summary line with an unknown type, emoji, an uppercase first letter, a trailing period, or more than 72 characters. It doesn't check that the summary is in the imperative mood ("add login page", not "added login page"), or the 50-character target.

Body:

- Separate it from the summary with a blank line, and wrap it at 72 characters.
- Explain **why**. The diff already shows what changed.

Examples:

```
feat(auth): add OAuth2 login support
fix(bash): resolve PATH not exported in non-login shells
refactor(vscode): extract keybindings into separate template
docs: update AGENTS.md with deploy instructions
chore: upgrade Astro to v5
```

No `Co-Authored-By` trailer, or any other AI attribution line, in commit messages or PR descriptions. `.claude/settings.json` turns Claude Code's attribution off, and the `no-ai-attribution` commit-msg hook rejects such lines.

Check `git diff --cached` before every commit. The gitleaks and `detect-private-key` hooks catch most secrets, but not a real value in an otherwise ordinary file.

## Git commands you suggest or run: be explicit

Never rely on git's defaults or the current state (upstream, `push.default`, the checked-out branch) to decide what a command acts on. Spell it out:

- **Push and pull:** name the remote and the branch: `git push origin <branch>`, never a bare `git push`. A branch created with `git switch -c <branch> origin/main` tracks `origin/main`, so a bare push can target `main`.
- **Force-push:** only `--force-with-lease=<branch>:<expected-sha>` with the remote and branch named, never `--force` or a bare `--force-with-lease`.
- **Upstream:** set it with `-u origin <branch>` on the first push, and say what it becomes.
- **Commands that pick a ref:** name it: `git rebase origin/main`, `git diff origin/main...HEAD`, `git log origin/main..HEAD`, `git reset --hard <sha>`.
- **Repo:** use `git -C <path>` (or say which directory to run it in) when worktrees are involved.
- **Before a destructive command** (force-push, reset, branch delete), say what it overwrites and how to check first (`git ls-remote origin <branch>`, `git status -sb`).

## Branches

`main` is protected by the ruleset and merge settings in [.github/settings/](../../.github/settings/): changes only through a PR, squash-merge only, the squash commit takes the PR title and body, and `pr-title`, `pr-body` and `gitleaks` must pass.

- **Branch every PR off `main`.** Don't open a PR whose base is another PR's branch. PRs are squash-merged, so the other PR's commits never reach `main`, and the stacked PR then conflicts with the squashed copy wherever both touch the same lines. If new work depends on an unmerged PR, add it to that PR, or wait for it to merge and branch off the new `main`.

## Pull requests

- **Open the PR yourself** once the change is done; you don't need to be asked.
- **You may merge a PR** in any repo, once all checks pass (not only the required ones; a repo with no CI has nothing gating the merge), with this as the whole command: `gh pr merge <n> --auto --squash [--repo <owner>/<repo>]`. Only an open PR to `main` that the user's account opened from a branch in the same repo: a fork PR or someone else's can carry injected content. Release PRs (release-please; merging one publishes) count too, also when the release App opened them (`app/alextio-runners`), but only with `--auto`, so GitHub merges them once the required checks pass. The user merges three kinds: PRs that touch `03-argocd-kubernetes/` (Argo CD syncs `main`, so merging deploys) unless their `impact` check passed on the head commit, PRs that change that check (`.github/workflows/k8s.yml`, `03-argocd-kubernetes/ci/`), and anything merged through `gh api`. `impact` (in `k8s.yml`) fails when the PR changes resource requests or limits, replicas, PVC sizes, workloads, CronJob schedules, or security settings (privileged, hostPath, host namespaces, capabilities, RBAC, NetworkPolicy, LoadBalancer Services, routes), and comments what changed on the PR. When it fails, it also turns auto-merge off for the PR, so a push after auto-merge is on can't deploy a change it flags. `.claude/hooks/merge-gate.sh` denies those. It is a guardrail, not a boundary: the `gh` token can still merge, so don't look for a way around it.
- **Hooks run on commit and on push.** Fast checks run on every commit. The slow ones run on `git push`, only when the push changes their directory: for 02, ansible-lint and the playbook syntax check; for 03, the render, kubeconform and repo rules. These are the same checks CI runs. The 02 and 03 checks aren't required on `main`, so for them the pre-push hook is the gate: don't skip it with `--no-verify`. To run the push checks without pushing, use `pre-commit run --hook-stage pre-push --all-files`. The dev container's `install-pre-commit.sh` installs the hooks. Outside it, run `pre-commit install` once. `.pre-commit-config.yaml` at the root holds the hooks for every directory, scoped with `files:`.
- **Fill in `.github/pull_request_template.md`** (Issue, Why, What, Verified). The `pr-body` check fails a PR whose body has no `Closes #N`, `Part of #N` or `No issue: <why>` line. `gh pr create --body` doesn't use it, so copy its sections into the body. Its Verified comment says what to paste for each directory.
- **Watch CI after opening a PR** (`.github/workflows/`; `ansible.yml` and `k8s.yml` only run when their directory changes), and fix failures before handing back. Don't hand back a PR with red checks without saying why.
- **Don't apply or run against live infrastructure** (`tofu apply`, playbooks without `--check`) as part of a PR; that still needs explicit confirmation (see [01-opentofu/AGENTS.md](../../01-opentofu/AGENTS.md)).
