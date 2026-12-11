# Adding a role

When the user says "add a role for X" (02-ansible-rewrite), do it end to
end without asking first:

1. Open the issue yourself ([docs/plan/AGENTS.md](../plan/AGENTS.md)),
   create a worktree on a new branch for it
   ([issue-sessions.md](issue-sessions.md)), and write the role
   ([02-ansible-rewrite/CLAUDE.md](../../02-ansible-rewrite/CLAUDE.md#add-a-tool-role)).
2. Only the role. Don't ask which playbooks or groups should use it, and
   don't add it to any.
3. Pin the default to the latest stable release, as an exact version.
   Never a moving target (`stable`, `latest`, `lts`, a branch).
4. Open the PR with `Closes #N`, and once **all** checks pass turn on
   auto-merge as [git.md](git.md) says.
