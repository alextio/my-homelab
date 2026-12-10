# Ad-hoc fixes

When the user asks for a standalone fix outside the session's issue, the
main thread doesn't do it itself. It spawns one subagent for it (T3
`delegate_task` with `isolation: "worktree"`, or the native agent tool),
so the main context stays small ([issue-sessions.md](issue-sessions.md)).
When the subagent reports back, the main thread relays the report in a
line or two.

## The subagent

1. Opens the issue as [docs/plan/AGENTS.md](../plan/AGENTS.md) says,
   with the `ad-hoc` label.
2. Branches off `origin/main` as `<type>/<N>-<slug>`, makes the change,
   commits, pushes, and opens the PR with `Closes #N`
   ([git.md](git.md)).
3. Waits for **all** checks to pass, not only the required ones: in
   homelab only `pr-title`, `pr-body` and `gitleaks` are required until
   #36, so a red Molecule run wouldn't stop the merge. If a check
   fails, it tries one more round of fixes at most.
4. If every check is green and the PR touches no protected path, turns
   on auto-merge with this as the whole command:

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

A PR that touches a protected path (`03-argocd-kubernetes/`, `.github/`,
`.claude/`) doesn't get auto-merge; the report says the user must merge
it. The subagent never runs anything against live infrastructure
(`tofu apply`, playbooks without `--check`): applying stays with the
user.

`.claude/hooks/merge-gate.sh` allows the auto-merge only for a PR that
is open, targets `main`, was opened by the user's account from a branch
in the same repo, closes an issue in `alextio/my-homelab` that has the
`ad-hoc` label, isn't a release PR, and touches no protected path.

## Security

Nobody reads the diff before it reaches `main`. The agent holds the
user's admin token, so the hook is a guardrail, not a boundary. The
agent applies the `ad-hoc` label itself, so the label marks a fix as
eligible, not as approved: the protected-path list is what actually
limits what merges unreviewed.
