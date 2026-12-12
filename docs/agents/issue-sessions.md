# One session, one issue

A session works on one GitHub issue. Every API call re-reads the whole
context, so a long session that switches topics pays for all the earlier
topics on every call (see the 2026-12-05 session report: one
"proceed with the plan" turn grew from 53k to 364k tokens of context and
cost 29.7M tokens).

## Starting

- **The root checkout stays on `main`.** Every session and thread in it
  shares one working tree and one current branch, so a branch switch
  there moves all of them. Any change that will become a PR (an issue
  session, an ad-hoc fix, a one-off request) gets its own worktree
  before the first file edit.
- In the root checkout, the `main-branch` SessionStart hook
  fast-forwards `main` to `origin/main` when it is clean. On any other
  branch, or with uncommitted changes, it only warns: it never stashes
  or switches, since another session may be working there. Linked
  worktrees are left alone.
- The user starts a session with "work on #N". Read the issue, and the
  section of the design note it links to, not the whole note.
- Before the first edit, create a worktree on a new `<type>/<N>-<slug>`
  branch (e.g. `feat/71-orca-role`) off `origin/main`, and work there:
  `git worktree add .claude/worktrees/<N>-<slug> -b <type>/<N>-<slug>
  origin/main`, then `EnterWorktree` with that `path` (`EnterWorktree`
  with a `name` picks its own branch name). The `root-on-main` hook
  blocks `git checkout -b`, `git switch -c` and switching to a branch
  other than `main` in the root checkout.
- In a linked worktree, the `issue-scope` hook reads the number from the
  branch name and reminds you of it on every prompt. It reads the
  session's current directory, so it follows `EnterWorktree`. In the
  root checkout it prints nothing.

## When the user diverges

- A request that would change files outside the issue's scope: say so,
  and offer to open a new issue for it (format in
  [docs/plan/AGENTS.md](../plan/AGENTS.md)) instead of doing it here.
  The user decides.
- A quick question that changes nothing ("why is X installed there?"):
  answer it inline. No issue.
- Work on `main` or a branch with no issue number: when the topic changes
  and the session is long, suggest starting a fresh session.

## Finishing

When the PR for the issue is open, the session is done. Say so, and
name the next issue if there is one. Don't start the next issue in the
same session.

In an orchestrated run ([orchestrating.md](orchestrating.md)), the
session is a subagent: it opens the PR, waits for its checks, reports
back to the orchestrator, and stops. It doesn't merge or turn on
auto-merge; the orchestrator does.

Outside a run, once all checks pass, you may turn on auto-merge for the
PR yourself (a release PR too, only through auto-merge), unless the
user merges it (one that touches `03-argocd-kubernetes/` and failed its
`impact` check; see [git.md](git.md)).
