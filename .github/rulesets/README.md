# Repository rulesets

GitHub doesn't read these files. They are the source of truth for the
rulesets on the repo; apply a change with `gh api` (commands below) after
the PR that changes the file merges.

`main.json` protects the default branch:

- no deletion, no force-push, linear history
- changes only through a pull request, squash-merge only
- required checks: `pr-title` and `gitleaks` (both run on every PR).
  `integration_id` 15368 is GitHub Actions, so only an Actions job can
  satisfy them. Don't add a path-filtered workflow (`ansible`, `k8s`)
  here: on a PR that doesn't touch its paths it never reports, and the
  PR can't merge.
- `bypass_actors` is empty, so admins are held to it too.

Create it (once):

```sh
gh api --method POST repos/alextio/my-homelab/rulesets \
  --input .github/rulesets/main.json
```

Update it (find the id with `gh api repos/alextio/my-homelab/rulesets`):

```sh
gh api --method PUT repos/alextio/my-homelab/rulesets/<id> \
  --input .github/rulesets/main.json
```

Squash title and body, and the merge buttons, are repo settings, not
ruleset rules:

```sh
gh api --method PATCH repos/alextio/my-homelab \
  -F allow_rebase_merge=false -F allow_merge_commit=false \
  -F allow_squash_merge=true \
  -f squash_merge_commit_title=PR_TITLE \
  -f squash_merge_commit_message=PR_BODY
```
