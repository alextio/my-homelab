# Git: commits, branches and pull requests

These rules apply to all three repos: this one, `02-ansible` and `03-argocd-kubernetes`.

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

The `commit-msg` hook in each repo's `.pre-commit-config.yaml` (`ci/check-commit-msg.sh` here) rejects a summary line with an unknown type, emoji, an uppercase first letter, a trailing period, or more than 72 characters. It doesn't check that the summary is in the imperative mood ("add login page", not "added login page"), or the 50-character target.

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

Don't commit unless the task calls for it (see the per-directory `AGENTS.md`), and check `git diff --cached` before every commit. The gitleaks and `detect-private-key` hooks catch most secrets, but not a real value in an otherwise ordinary file.

## Git commands you suggest or run: be explicit

Never rely on git's defaults or the current state (upstream, `push.default`, the checked-out branch) to decide what a command acts on. Spell it out:

- **Push and pull:** name the remote and the branch: `git push origin <branch>`, never a bare `git push`. A branch created with `git switch -c <branch> origin/main` tracks `origin/main`, so a bare push can target `main`.
- **Force-push:** only `--force-with-lease=<branch>:<expected-sha>` with the remote and branch named, never `--force` or a bare `--force-with-lease`.
- **Upstream:** set it with `-u origin <branch>` on the first push, and say what it becomes.
- **Commands that pick a ref:** name it: `git rebase origin/main`, `git diff origin/main...HEAD`, `git log origin/main..HEAD`, `git reset --hard <sha>`.
- **Repo:** use `git -C <path>` (or say which directory to run it in) when submodules or worktrees are involved.
- **Before a destructive command** (force-push, reset, branch delete), say what it overwrites and how to check first (`git ls-remote origin <branch>`, `git status -sb`).

## Branches

- **Never push to `main`.** Work on a branch. Branch protection on each repo's `main` (admins included) refuses the push anyway.
- **Branch every PR off `main`.** Don't open a PR whose base is another PR's branch. PRs are squash-merged, so the other PR's commits never reach `main`, and the stacked PR then conflicts with the squashed copy wherever both touch the same lines. If new work depends on an unmerged PR, add it to that PR, or wait for it to merge and branch off the new `main`.

## Pull requests

- **Open the PR yourself** once the change is done; you don't need to be asked.
- **Never merge a PR.** The user merges. In `03-argocd-kubernetes`, merging deploys (Argo CD syncs `main`), so merging is the user's go/no-go. `.claude/settings.json` denies `gh pr merge`. That is a guardrail, not a boundary: the `gh` token can still merge through `gh api`, so don't look for a way around it.
- PRs are squash-merged and the branch is deleted on merge. The squash commit takes the PR title, so the PR title follows the commit format above. The `pr-title` workflow checks it with the same script as the commit-msg hook.
- **pre-commit runs on every commit.** The dev container's `install-pre-commit.sh` installs the hooks in all three repos. Outside it, run `pre-commit install` once per repo. Don't skip hooks with `--no-verify`.
- **Fill in the repo's `.github/pull_request_template.md`** (Why, What, Verified). `gh pr create --body` doesn't use it, so copy its sections into the body. Its Verified comment says what to paste for that repo.
- **Watch CI after opening a PR** in a repo that has workflows (`.github/workflows/`), and fix failures before handing back. Don't hand back a PR with red checks without saying why.
- **Don't apply or run against live infrastructure** (`tofu apply`, playbooks without `--check`) as part of a PR; that still needs explicit confirmation (see [01-opentofu/AGENTS.md](../../01-opentofu/AGENTS.md)).

## Submodules

Open the submodule PR and get it merged first, then open a PR here that bumps the pointer to the squashed commit on that repo's `main`. The `submodule-pointers-on-main` pre-push hook (`ci/check-submodule-pointers.sh`) rejects a pointer that isn't on it.
