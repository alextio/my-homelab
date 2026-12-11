# One session, one issue

A session works on one GitHub issue. Every API call re-reads the whole
context, so a long session that switches topics pays for all the earlier
topics on every call (see the 2026-12-05 session report: one
"proceed with the plan" turn grew from 53k to 364k tokens of context and
cost 29.7M tokens).

## Starting

- In the root checkout, the `main-branch` SessionStart hook puts a new
  or cleared session on an up-to-date `main`, stashing tracked changes
  first (its output says how to get them back). Linked worktrees are
  left alone.
- The user starts a session with "work on #N". Read the issue, and the
  section of the design note it links to, not the whole note.
- Branch off `main` as `<type>/<N>-<slug>` (e.g. `feat/71-orca-role`).
  The `issue-scope` hook reads the number from the branch name and
  reminds you of it on every prompt.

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
PR yourself, unless the user merges it (a release PR, or one that
touches `03-argocd-kubernetes/` and failed its `impact` check; see
[git.md](git.md)).
