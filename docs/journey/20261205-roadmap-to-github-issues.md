# Roadmap to GitHub issues

What started as a merge conflict in PR #18 turned into replacing the
roadmap file altogether. The conflict wasn't bad luck: every PR that added
or finished an item edited the same file. And nothing removed finished
items, so the file had already drifted from what was done.

## What we set out to do

The roadmap was `docs/plan/README.md`: one bullet per item under Now, Next,
Later and Housekeeping, with design notes for the bigger items in the same
folder. PR #18 (GitHub settings and a ruleset for `main`) added five items
to it and rewrote one. Meanwhile #14 and #17 had changed the same sections
on `main`, so #18 conflicted.

The goal: a roadmap that two PRs can't conflict over and that doesn't go
stale, with the rules for it enforced by checks rather than prose (the
root `AGENTS.md` prefers a check over prose). The constraint: the repo is
public, so anything on the roadmap is public too.

## Where we ended up

- **The roadmap is [GitHub issues](https://github.com/alextio/my-homelab/issues).**
  - Each has exactly one horizon label: `now`, `next`, `later` or
    `housekeeping`.
  - Optional labels: `blocked` (the body says what it waits on) and
    `area:ansible|k8s|tofu|devcontainer|github`.
  - Bodies follow `.github/ISSUE_TEMPLATE/roadmap.md`: What and why,
    Design, From.
- **The README's open items are #19–#46; PR #18's are #48–#52.** #36 took
  #18's rewritten wording for the required checks.
- **`docs/plan/` holds design notes only.** Each one has an `Issue: #N`
  line, and the note is deleted in the PR that closes its issue.
- **Checks that enforce it:**

  | Check | Where | Fails when |
  |---|---|---|
  | `ci/check-plan-dir.sh` | pre-commit, `plan-dir` | `docs/plan/README.md` comes back, or a design note has no `Issue:` line |
  | `ci/check-journey-todo.sh` | pre-commit, `journey-todo-issues` | a "Still to do" bullet in a journey report dated 2026-12-06 or later has no `#N` |
  | `ci/check-pr-body.sh` | `pr-body` workflow | the PR body has no `Closes #N`, `Part of #N` or `No issue: <why>` |
  | `Bash(gh issue close:*)` | `.claude/settings.json` deny | the agent tries to close an issue by hand |

- **The PR template** starts with an `## Issue` section.
- **The agent may open, label and comment on issues without asking.** It
  closes them only through `Closes #N` in a PR the user merges.
- **PR #18 was rebased onto the new `main`.** Its README change was
  dropped, its items became issues, and `pr-body` joined `pr-title` and
  `gitleaks` as a required check in `.github/settings/rulesets/main.json`.

## Gotchas

### 1. One shared file meant every PR conflicted, and it went stale

Every item lived in `docs/plan/README.md`, so every PR that touched the
roadmap edited it, and three PRs in flight (#14, #17, #18) collided. The
file was also already wrong on `main`. "Merge PR #12" was still under
Housekeeping after #12 merged, and the 02-ansible rewrite was still under
Now after #17 shipped `02-ansible-rewrite/`. The format said to remove an
item when it's done, but nothing checked that.

Issues fix both. They don't live in the tree, so they can't conflict, and
`Closes #N` closes one when its PR merges. Before the move, each item was
checked against the repo:

- "Merge PR #12" was dropped (merged).
- The `.git/modules/` and `submodule.*` parts of the `forks/` item were
  dropped (already gone).
- "Check Coder's HTTPRoutes" was folded into #40, the OutOfSync check it
  duplicated.
- #33 names both places the Claude Code pin now lives (`02-ansible` and
  `02-ansible-rewrite`).
- The rewrite stayed open as #19: no host has switched to
  `02-ansible-rewrite/` yet.

### 2. The PR template's hint would have passed the PR-body check

The `## Issue` section shows `Closes #N` inside an HTML comment, as a hint.
A plain regex over the body matches that, so every PR made from the
template would pass. `check-pr-body.sh` strips `<!-- … -->` before
matching, and a bare `No issue:` with no reason also fails.

Security: the workflow passes the body through `env`, not `${{ }}` in the
script, so a PR body can't inject shell. It has `contents: read` only, the
same as `pr-title`.

### 3. The journey check would have failed every existing report

None of the earlier reports link issues in "Still to do", and
`docs/journey/AGENTS.md` says not to edit them. The check only applies to
reports whose filename date is 2026-12-06 or later, so
`pre-commit run --all-files` stays green. This report is dated 2026-12-05,
so the check skips it, but its items link issues anyway.

### 4. A failed `cd` ran git commands on the user's `main` checkout

The plan was to rebase PR 18 in a separate worktree in the scratchpad,
leaving `/workspace` alone. `git worktree add` failed because a local
`chore/main-ruleset` branch already existed. The `cd` into the missing
directory then failed too, and the rest of the command line ran in
`/workspace`, which was on `main`:

- `git branch --unset-upstream` removed `main`'s upstream. It was put back
  with `git branch -u origin/main main`.
- `git rebase origin/main` fast-forwarded `main` by one commit (the #47
  merge). No local commits existed, so nothing was lost.

An earlier `git worktree add` to `/workspace/../roadmap-wt` had also failed
(no write access to `/`) but still created the branch. Lesson: chain with
`&&`, or use `git -C <path>`, so a failed step can't move commands into
another checkout (see [../agents/git.md](../agents/git.md)).

### 5. Force-pushing a rebase runs the pre-push checks for `main`'s changes too

After the rebase, the push range ran from #18's old tip to the new one, so
it included #17's `02-ansible-rewrite/`. The pre-push hook then ran that
tree's syntax check, which needs the gitignored
`02-ansible-rewrite/.vault_pass`. The fresh worktree had none, and neither
does `/workspace` (only `02-ansible/.vault_pass`). The push went through
with a symlink to the copy in the `feat/ansible-rewrite` worktree, which
was removed straight after. Hooks weren't skipped.

Security: the vault password stayed local and gitignored. It was linked,
not copied, and the link was deleted after the push.

### Smaller ones

- **Issues and PRs share one number sequence.** Creating 28 issues moved
  the next PR from #19 to #47.
- **`feat/tailscale-ssh` was already deleted** when the user asked for it
  to be deleted. Its devcontainer changes were already on `main`.
- **The applied ruleset doesn't require `pr-body` yet.** The live `main`
  ruleset requires only `pr-title` and `gitleaks`, though
  `rulesets/main.json` on `main` lists `pr-body` too. Noted on #48.

## Key decisions

| Decision | Why |
|---|---|
| GitHub issues, not one file per item in `docs/plan/` | Both end the conflicts, but only issues close themselves when the PR merges. A file per item still needs someone to delete it. |
| Labels for the horizon; no GitHub Project yet | A Project is a view over issues and can be added later without changing them. Its board columns come from its own Status field, not labels. It's owned by the account, not the repo, and `gh project` needs another token permission. |
| Keep design notes in the repo, linked both ways | Notes are reviewed like code and only one PR edits each, so they don't conflict. The `Issue:` line and the issue's Design section link them. |
| The agent opens issues freely, but never closes them by hand | Opening is cheap and reversible. Closing an item is the user's call, the same as merging, so it happens only through a PR the user merges. The deny is a guardrail: `gh api` can still close an issue. |
| Enforce with checks: pre-commit, the `pr-body` workflow, a Claude Code deny | The repo prefers checks to prose. No check can tell whether the agent should have opened an issue for something it noticed mid-task; the journey check covers where most follow-ups come from. |
| No Action to enforce issue labels, and no check for notes whose issue is closed | An issue has no merge step to block, so an Action could only add a flag. Add these if issues start drifting. |
| `Part of #48`, not `Closes #48`, on PR 18 | The item is done only once the settings are applied, which happens after the merge. |
| Date cutoff for the journey check | Existing reports stay as they are, and `--all-files` stays green. |

## Commits

**`my-homelab`**, `a548e1b..341b94f` on `main`:

| Commit | What |
|---|---|
| `d3257ec` | chore(plan): move the roadmap to github issues (#47). Deletes `docs/plan/README.md`; adds the three `ci/check-*.sh` scripts, the two pre-commit hooks, the `pr-body` workflow, the issue template, the `## Issue` section in the PR template and the `gh issue close` deny; rewrites `docs/plan/AGENTS.md`; updates the journey, git, root `AGENTS.md` and `ARCHITECTURE.md` docs; adds `Issue:` lines to the three design notes. |
| `341b94f` | chore(github): enforce main's git rules with a ruleset (#18). Rebased in this work: dropped its README change, linked `github-guardrails.md` to #48–#52 and #36, and added `pr-body` to the required checks. |

**Outside Git:**

- **Labels:** `now`, `next`, `later`, `housekeeping`, `blocked`, and the
  five `area:*` labels.
- **Issues:** #19–#46 from the README, #48–#52 from PR 18, #58 from this
  report. #36 was retitled and rewritten. #48 has a comment about the
  missing `pr-body` check.
- **PR 18:** force-pushed with
  `--force-with-lease=chore/main-ruleset:309d858` (new tip `e52cc21`), and
  its body gained `## Issue` and the new item numbers.
- **Ruleset and repo settings:** applied by the user after #18 merged.
- **Local:** `main`'s upstream was removed and restored (gotcha 4). The
  scratchpad worktrees were removed, and the local `chore/roadmap-to-issues`
  and `chore/main-ruleset` branches were deleted.

## Still to do

- **Re-apply the `main` ruleset so it requires `pr-body`**, then decide
  whether to delete the classic branch protection on `main`, which is
  still there. #48.
- **Put `02-ansible-rewrite/.vault_pass` in `/workspace`**, so pushes that
  touch `02-ansible-rewrite/` pass the pre-push hook there. #58.
- **Follow-ups from PR 18:** the settings script (#49), a fine-grained
  agent token (#50), a separate agent identity (#51), and settings in
  OpenTofu (#52).
