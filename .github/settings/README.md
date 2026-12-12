# Repository settings as code

GitHub doesn't read these files. They are the source of truth for the
repo's settings and rulesets; apply a change with `gh api` (commands
below) after the PR that changes the file merges. Applying needs an
admin token, so the user runs these, not an agent.

## `repo.json`: merge settings and who can open PRs

- squash-merge only (merge commits and rebase-merge off)
- the squash commit on `main` takes the PR title and the PR body, so
  it is always the title `pr-title` checked, and commit bodies from the
  branch (which no CI check reads) never reach `main`
- the branch is deleted on merge
- only collaborators (people with write access) can open a pull request;
  the repo is public, and strangers' PRs aren't wanted for now
- auto-merge is allowed: an agent turns it on for its PR, and GitHub
  merges it once the required checks below pass. The agent's limits
  (release PRs only through auto-merge, nothing in
  `03-argocd-kubernetes/` unless its `impact` check passed) are in
  `docs/agents/git.md` and `.claude/hooks/merge-gate.sh`

```sh
gh api --method PATCH repos/alextio/my-homelab \
  --input .github/settings/repo.json
```

PATCH only changes the keys in the file; every other setting stays as
it is. Check the result with:

```sh
gh api repos/alextio/my-homelab --jq '{allow_squash_merge,allow_merge_commit,allow_rebase_merge,squash_merge_commit_title,squash_merge_commit_message,delete_branch_on_merge,pull_request_creation_policy,allow_auto_merge}'
```

## `rulesets/main.json`: protection for the default branch

- no deletion, no force-push, linear history
- changes only through a pull request, squash-merge only
- required checks: `pr-title`, `pr-body` and `gitleaks` (all run on every PR).
  `integration_id` 15368 is GitHub Actions, so only an Actions job can
  satisfy them. Don't add a path-filtered workflow (`ansible`, `k8s`)
  here: on a PR that doesn't touch its paths it never reports, and the
  PR can't merge.
- `bypass_actors` is empty, so admins are held to it too.

Create it (once):

```sh
gh api --method POST repos/alextio/my-homelab/rulesets \
  --input .github/settings/rulesets/main.json
```

Update it (find the id with `gh api repos/alextio/my-homelab/rulesets`):

```sh
gh api --method PUT repos/alextio/my-homelab/rulesets/<id> \
  --input .github/settings/rulesets/main.json
```
