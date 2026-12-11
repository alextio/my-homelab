# Ad-hoc fixes

When the user asks for a standalone fix outside the session's issue, the
main thread doesn't do it itself. It spawns one subagent for it (T3
`delegate_task` or the native `Agent` tool, either one with
`isolation: "worktree"`), so the main context stays small
([issue-sessions.md](issue-sessions.md)). Without `isolation:
"worktree"`, a native `Agent` shares the parent's checkout, and step 2's
branch switches the parent's branch too.
When the subagent reports back, the main thread relays the report in a
line or two.

## The subagent

1. Opens the issue as [docs/plan/AGENTS.md](../plan/AGENTS.md) says.
2. Works in its own worktree on a new `<type>/<N>-<slug>` branch off
   `origin/main`, never in the root checkout; makes the change,
   commits, pushes, and opens the PR with `Closes #N`
   ([git.md](git.md)).
3. Waits for **all** checks to pass, not only the required ones: in
   homelab only `pr-title`, `pr-body` and `gitleaks` are required until
   #36, so a red Molecule run wouldn't stop the merge. If a check
   fails, it tries one more round of fixes at most.
4. If every check is green, turns on auto-merge with this as the whole
   command ([git.md](git.md)):

   ```sh
   gh pr merge <n> --auto --squash
   ```

   then waits for it (`gh pr checks <n> --watch`) and checks that
   `gh pr view <n> --json state` says `MERGED`.
5. Ends with this report and nothing else:

   ```
   Issue: #N
   PR: <url>
   Checks: <each check: pass/fail/pending>
   Merged: yes | no: <why>
   Blocked: <what needs the user, or "nothing">
   ```

A PR that touches `03-argocd-kubernetes/` (merging deploys) gets
auto-merge only when its `impact` check passed (no change to resource
reservations or security); otherwise the report says the user must
merge it (`.claude/hooks/merge-gate.sh` denies it). The subagent never runs
anything against live infrastructure (`tofu apply`, playbooks without
`--check`): applying stays with the user.

## Security

Nobody reads the diff before it reaches `main`. The agent holds the
user's admin token, so the hook is a guardrail, not a boundary: green
checks are the only gate.
