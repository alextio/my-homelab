# Orchestrated runs

An experiment (#80): Claude works through a list of issues without
waiting on the user between them. The main session is the
**orchestrator**. It hands each issue to its own subagent, and turns on
auto-merge for the PR the subagent opens. GitHub merges once the
required checks pass. Nobody reviews the diff first: green checks are
the only gate.

The user names the issues the run covers when starting it.

## Why subagents

Each issue's file reads, CI logs and fixes stay in its subagent's
context, and only a short report comes back. The orchestrator's context
stays small, which is what [issue-sessions.md](issue-sessions.md) asks
of a session.

## The orchestrator

- Works on one issue at a time, in the order of the list. The next issue
  starts once the previous PR has merged (or, for a phase with no PR,
  once its subagent reports it done).
- Doesn't edit files, commit or push. Subagents do the work.
- For each issue, spawns one subagent with `isolation: "worktree"`
  (T3 `delegate_task` or the native `Agent` tool), so its branch never
  touches the orchestrator's checkout, and with this prompt:
  "Work on #N, following AGENTS.md and docs/agents/issue-sessions.md.
  You are a subagent in an orchestrated run (docs/agents/orchestrating.md):
  open the PR, wait for its checks, and end with the report it
  describes. Don't merge and don't turn on auto-merge."
- Reads the report, then checks the PR itself (`gh pr checks <n>
  --repo <owner>/<repo>`). If all checks are green and nothing is
  blocked, it turns on auto-merge with this as the whole command:

  ```sh
  gh pr merge <n> --auto --squash --repo <owner>/<repo>
  ```

  `.claude/hooks/merge-gate.sh` allows it, in any repo, only for a PR
  that is open, targets `main` and was opened by the user's account from a branch in the same
  repo, or a release PR the release App opened (only with `--auto`). It
  denies it for a PR that touches
  `03-argocd-kubernetes/` whose `impact` check didn't pass, and for a
  PR that changes that check ([git.md](git.md)); the user merges those.
  The PR must still pass all its checks: in a repo with no CI, nothing
  gates the merge. The hook checks the PR as it is at that moment, so
  nobody pushes to the branch afterwards. If it needs a fix, turn auto-merge off
  first (`gh pr merge <n> --disable-auto --repo <owner>/<repo>`), and
  ask the subagent for the fix.
- Waits for the merge with one blocking call (`gh pr checks <n> --watch
  --repo <owner>/<repo>`), then checks that `gh pr view <n> --json state`
  says `MERGED`.

## The subagent

Follows [issue-sessions.md](issue-sessions.md) for its one issue, then
ends with this report and nothing else:

```
Issue: #N
PR: <url>, or "none: <why>" for a phase with no PR
Checks: <each required check: pass/fail>; others: <pass/fail/pending>
Changed: <one to three lines>
Blocked: <what needs the user, or "nothing">
```

## When to stop and hand back to the user

Stop the run, and say which issue it stopped on and why, when:

- a required check fails and one more round of fixes in the subagent
  doesn't make it pass;
- the hook denies the merge;
- the auto-merged PR doesn't merge (a conflict, a check that stays
  pending);
- the issue needs the user: a secret or token (#73 needs the Galaxy
  token from #65), repo settings its phase doesn't list (phases 2 and 4
  of `docs/plan/user-devtools-collection.md` apply the user_devtools merge
  settings and ruleset; #73's environment and Actions settings are the
  user's), or anything against live infrastructure;
- #74 comes up before #36 has merged. Auto-merge waits only for
  *required* checks, and in homelab those are `pr-title`, `pr-body` and
  `gitleaks`: without #36, an `02-ansible-rewrite` PR merges with
  Molecule red.

## Security

Nobody reads a diff before it reaches `main`. The agent holds the user's
admin token, so the hook is a guardrail, not a boundary. The author and
fork checks keep text in an issue or a comment from getting a PR the
agent didn't write merged. In user_devtools, an auto-merged PR can change
the workflows on `main`, which can reach the `galaxy` environment and its
`GALAXY_API_KEY`. Release PRs auto-merge too (#118), so a change can
reach Galaxy with nobody reading it: a published version can't be
re-published, only followed by a fixed one.
