# GitHub guardrails as code

Issue: #48
Status: in progress (the files exist; applying them, the script and the
token are next)
Depends on: PR #18 merged and applied. Follow-ups: #49 (script), #50
(token), #51 (separate identity), #52 (OpenTofu), #36 (checks for 02 and 03).

## Why

`.github/settings/` keeps the repo's merge settings (`repo.json`) and the
ruleset for `main` (`rulesets/main.json`) in git, so they are reviewed like
any other change, and the agent rules they enforce could leave
`docs/agents/git.md`. But the files only describe the settings:

- **Nothing applies them.** The user runs `gh api` by hand after a merge.
  Merging a change to a file without running the command leaves the repo
  different from what the file says.
- **Nothing notices drift.** A change made in the GitHub UI is invisible
  until someone compares by eye.
- **Creating the ruleset isn't idempotent.** POST makes a second ruleset if
  one already exists; updating needs a PUT with its id.
- **Applying needs an admin token.** The agent's `gh` token is the user's,
  with `repo` scope on a repo the user owns, so it is admin: it can change
  rulesets and settings, and it can merge. Agents may merge their own
  PRs (#97); the shared `merge-gate` hook denies other people's and
  fork PRs, release PRs merged without `--auto`,
  PRs that touch `03-argocd-kubernetes/` whose `impact` check didn't
  pass (#98), PRs that change that check, and merging through `gh api`,
  but that only stops the commands it recognises.
- **Those merge limits aren't enforced.** No token permission splits
  "push a branch" from "merge a PR": both need Contents write.
- **Path-filtered checks can't be required.** `ansible` and `k8s` don't
  report on PRs outside their directories, so requiring them would block
  those PRs. Only `pr-title`, `pr-body` and `gitleaks` are required; for 02 and 03 the
  pre-push hook is still the gate.

## Options

### Settings: apply and detect drift

1. **JSON files plus manual `gh api` (now).** No new tools or secrets. Has
   every gap above.
2. **JSON files plus `ci/github-settings.sh apply|check` (preferred next).**
   `apply` PATCHes the repo, then PUTs the ruleset found by name or POSTs
   it if missing, which fixes idempotency. `check` compares the live
   settings with the files and exits non-zero on drift. The user runs it
   with their own token; it needs no stored secret. Drift is still only
   found when someone runs `check`.
3. **OpenTofu with the `integrations/github` provider.** A new root,
   `01-opentofu/github/`, with `github_repository` and
   `github_repository_ruleset`, imported from the live repo. `tofu plan`
   shows drift and `tofu apply` fixes it, the same workflow as Proxmox.
   Costs: another local state file to keep safe (state is local, see
   `01-opentofu/AGENTS.md`), an admin token in the provider, and
   `github_repository` manages many more attributes than the six we care
   about, so an import has to be checked so that no apply changes
   something unintended (or, on destroy, archives or deletes the repo).
   Worth it when there is more than one repo, or drift turns up.
4. **Scheduled CI drift check.** Runs `check` (or `tofu plan`) nightly.
   The Actions `GITHUB_TOKEN` can't read rulesets and admin settings, so it
   needs an admin token stored as an Actions secret. Rejected for now: that
   puts an admin credential where any workflow on a pushed branch can read
   it.
5. **The Probot "settings" app (`.github/settings.yml`).** Applies on
   push to `main`. Rejected: it gives a third-party app admin on the repo.

### Agent access: who can change settings and merge

1. **The user's token (now).** Admin. Everything above is a guardrail.
2. **A fine-grained PAT for the agent (preferred next).** This repo only;
   Contents, Pull requests read and write; Actions and Metadata read;
   Workflows write only if the agent should edit `.github/workflows/`;
   Administration and Secrets no access. The agent can no longer change
   settings or rulesets, or run `apply`. It can still merge.
3. **A separate identity (machine user or GitHub App) with the write role
   (later).** Then set `required_approving_review_count: 1` in the ruleset
   and add the admin role as a bypass actor with `"bypass_mode":
   "pull_request"`, so the user's own PRs still merge without a review.
   The agent can't approve its own PR, and the user's approval is the
   merge gate. Waits on option 2 working, and on the GitHub App or machine
   user decision.

**Agents merge (#80, #97).** An agent turns on auto-merge
(`gh pr merge --auto --squash`) once all checks pass, and GitHub merges
with no review (`allow_auto_merge` in `repo.json`).
The `merge-gate` hook from
[my-agent-rules](https://github.com/alextio/my-agent-rules#let-agents-merge)
allows it in repos with a `.github/agent-merge.json`, on open PRs to
`main` the user's account opened from the same repo (in a repo with no
CI, nothing gates the merge), and on release PRs, also from the release
App, with `--auto` only (#118). It denies it for PRs that touch
`03-argocd-kubernetes/` unless the `impact` check in `k8s.yml` passed
on the head commit (#98: no change to resource requests/limits ×
replicas, PVC sizes, workloads, CronJob schedules or security
settings), for PRs that change `agent-merge.json`, and for PRs that
change that check
(`.github/workflows/k8s.yml`, `03-argocd-kubernetes/ci/`), since a PR's
own workflow decides whether it passes. `impact` reads reservations,
not real use: an image upgrade that changes real CPU, memory or disk
use passes it. `impact` isn't a required check and the hook checks it
only when auto-merge is turned on, so when `impact` fails on a later
push, the job turns auto-merge off for the PR itself and says so in its
comment.
This conflicts with option 3: there, the user's approval is the merge
gate. Option 3 needs a way for the agent's approval to count, or agents
stop merging when it lands.

### Required checks for 02 and 03

Replace the `paths:` filters in `ansible.yml` and `k8s.yml` with a first
job that detects changes, so the workflow always reports and the heavy jobs
skip as success. Then add `lint`, `vault` and `validate` to
`rulesets/main.json`. Tracked in #36.

## Security

- **Admin token:** today the agent holds one (the user's). Option 2 takes
  Administration away from the agent; options 2 and 3 for settings keep
  the admin token on the user's machine only. Options 4 and 5 would put
  admin rights in CI or a third-party app; that's why they're rejected.
- **Workflows write:** a token that can push a workflow can make CI read
  the repo's Actions secrets. Give the agent's PAT no Workflows permission
  unless it needs to edit workflows, and keep secrets out of Actions.
- **No bypass on the ruleset:** the user can't push a hotfix to `main`
  either; an emergency means editing or disabling the ruleset in the UI,
  a visible step. Option 3 for agent access adds a `pull_request` bypass
  for admins, which still requires a PR.
- **OpenTofu state** (settings option 3) holds the repo's settings, not
  secrets, but the provider token must stay out of the state and the repo.

## Open questions

- Keep the classic branch protection on `main` alongside the ruleset, or
  delete it once the ruleset is verified? (GitHub enforces the stricter of
  the two.)
- GitHub App or machine user for the agent? An App's tokens are short-lived
  and scoped per install, but it needs a private key; a machine user is
  simpler but takes another account.
- Should `check` run in the pre-push hook when `.github/settings/` changes?
  It would need the pusher's token to have admin read, which the agent's
  PAT (option 2) won't.
