# A ruleset for main

The goal was to stop relying on agents reading the git rules in
`docs/agents/git.md`, and to enforce them instead. The first finding was
that the CI we already had enforced nothing: no check was required to
merge. So the work started at GitHub's own settings, kept as files in the
repo, and the prose they make redundant came out of the agent docs.

## What we set out to do

The git rules for agents (never push to `main`, squash-merge, the PR title
becomes the commit, never merge) lived as instructions in `AGENTS.md` and
`docs/agents/git.md`. An agent that skipped or misread them would only be
stopped where something happened to check.

The goal: replace as many of those rules as possible with checks (CI, lints,
GitHub settings), and keep the prose only for what can't be checked. The
constraints:

- CI adds friction and, for an agent, tokens: every failure it finds after
  a push costs a wait, a log read and another push.
- Applying anything to the live repo is the user's call; the agent only
  writes the files and the commands.

## Where we ended up

- `.github/settings/` holds the repo's GitHub configuration as files. GitHub
  doesn't read them; `.github/settings/README.md` has the `gh api` commands
  that apply them.
  - `repo.json`: squash-merge only, the squash commit takes the PR title and
    the PR body, branches are deleted on merge.
  - `rulesets/main.json`: a **ruleset** (GitHub's newer form of branch
    protection) for the default branch: no deletion, no force-push, linear
    history, changes only through a PR, squash only, and `pr-title`,
    `pr-body` and `gitleaks` required. No bypass actors, so admins are held
    to it too.
- Applied to the live repo: the merge settings match `repo.json`, and the
  ruleset `main` (id 28802271) is active. Its required checks are
  `pr-title` and `gitleaks`; `pr-body` isn't applied yet (gotcha 6). The
  classic branch protection is still on alongside it.
- The squash commit on `main` is now the PR title plus the PR body
  (Issue, Why, What, Verified), as `341b94f` and later merges show.
- Removed from the agent docs, because the ruleset enforces them: "never push
  to `main`" (root `AGENTS.md`, `docs/agents/git.md`), "PRs are
  squash-merged and the squash commit takes the PR title" (`git.md`), and
  "`main` is protected: work on a branch and open a PR"
  (`02-ansible/CLAUDE.md`, `03-argocd-kubernetes/AGENTS.md`). `git.md` now
  says in one line what protects `main` and where.
- "Never merge a PR" stays as prose: nothing enforces it yet (gotcha 5).
- [docs/plan/github-guardrails.md](../plan/github-guardrails.md) records
  the limits of this approach and the options for each.

## Gotchas

### 1. CI was advisory: no check was required on `main`

Branch protection on `main` had `enforce_admins` and a required PR, but no
required status checks. `pr-title`, `gitleaks`, `ansible` and `k8s` could
all fail and the PR would still merge. Every CI-based rule depended on the
person merging looking at the checks. It was a known trade-off (the
pre-push hook was "the gate" while one person opens PRs), but it also meant
an agent skipping the hook with `--no-verify` met no check at all.

### 2. A single-commit PR landed with its commit title, not the PR title

`squash_merge_commit_title` was `COMMIT_OR_PR_TITLE`. With that setting,
GitHub uses the commit's own message when a PR has exactly one commit. So
the PR title that `pr-title` checks wasn't necessarily what reached `main`.
It is now `PR_TITLE`, and the squash body is `PR_BODY`, so commit bodies
from the branch (which no CI check reads) don't reach `main` either.

Rebase-merge was also enabled, though the rules said PRs are
squash-merged. A rebase merge puts every branch commit on `main`, and CI
had only checked the title. It is now off.

### 3. A path-filtered workflow can't be a required check

`ansible.yml` and `k8s.yml` only run when their directory changes. A
required check that never reports blocks the PR forever, so requiring them
would have blocked every PR that doesn't touch 02 or 03. Only the
workflows that run on every PR (`pr-title`, `pr-body`, `gitleaks`) are
required. Making the others always report, with a first job that detects
changes, is #36.

### 4. Merge settings aren't ruleset rules

The ruleset can restrict merge methods (`allowed_merge_methods`), but the
squash commit's title and body, and the merge buttons, are repository
settings, set with a PATCH to `repos/<owner>/<repo>`, a different endpoint.
That's why there are two files. PATCH only changes the keys it is given,
so `repo.json` lists just the six settings we care about.

### 5. No token permission separates pushing a branch from merging

The agent's `gh` token is the user's, with `repo` scope on a repo the user
owns, so it is admin: it can change rulesets and settings, and it can
merge. `.claude/settings.json` denies `gh pr merge`, but `gh api` can still
merge. A fine-grained token without Administration access (#50) stops the
agent changing settings, but merging needs Contents write, the same
permission as pushing a branch. Only a separate identity for the agent,
plus one required approval (#51), makes "never merge" enforceable.

**Security consequence:** until #50, every guardrail here can be turned
off by the agent's own token. The ruleset protects against mistakes, not
against an agent that goes around it.

### 6. The files drifted from the live repo on the first day

`rulesets/main.json` was applied while it required `pr-title` and
`gitleaks`. When #18 was rebased onto #47 (which added the `pr-body`
workflow), `pr-body` was added to the file. The live ruleset didn't
change. Comparing the two after merge showed the difference: `pr-body` is
not required on `main`, although the file and `git.md` say it is.

This is the limitation the design note describes: nothing applies the files
or notices when they differ from GitHub. A plain diff of the file against
`gh api .../rulesets/<id>` also shows noise: the API returns defaults the
file doesn't set (`require_extra_approval_for_unattributed_changes`,
`required_reviewers`), so a check script (#49) has to compare only the
keys the file sets.

### Smaller ones

- **Creating a ruleset isn't idempotent.** POST to `.../rulesets` creates a
  second ruleset if one exists; updates need PUT with the id. Another reason
  for the apply script in #49.
- **The required checks are pinned to GitHub Actions**
  (`integration_id: 15368`), so only an Actions job can satisfy them, not
  another app posting a status with the same name.
- **No bypass actors means no hotfix push either.** In an emergency the
  user edits or disables the ruleset in the UI, which is a visible step.
- **The classic branch protection still applies.** GitHub enforces the
  stricter of the two, so keeping it changes nothing today; deleting it is
  the last part of #48.
- **The work was on a branch with unrelated uncommitted changes**
  (`feat/tailscale-ssh`), so the PR was built in a separate `git worktree`
  off `origin/main`, which left that work untouched.

## Key decisions

| Decision | Why |
|---|---|
| Ruleset instead of editing the classic branch protection | Rulesets can restrict merge methods and pin checks to an app, and their JSON can be stored and reapplied as is. |
| Settings as JSON files plus manual `gh api` | No new tools or secrets; the changes are reviewed in PRs. Accepted gap: nothing applies them or detects drift (gotcha 6), tracked in #49. |
| Not OpenTofu (`integrations/github`) yet | It would show drift in `tofu plan`, but adds a state file and an admin token, and `github_repository` manages far more than six settings. Worth it with a second repo or repeated drift: #52. |
| Not a scheduled CI drift check | Reading rulesets needs an admin token stored as an Actions secret, which any workflow pushed on a branch could read. |
| Not the Probot settings app | It gives a third-party app admin on the repo. |
| Require only checks that run on every PR | A path-filtered check never reports on other PRs and would block them (gotcha 3). |
| No bypass actors | The rules apply to the user too; an emergency goes through the UI, visibly. |
| Squash body is the PR body | The PR body is what `pr-body` checks and a reviewer reads; branch commit bodies are checked by nothing in CI. |
| Remove the prose only for rules the ruleset enforces | "Never merge", "branch every PR off `main`", explicit git commands and force-push with lease aren't enforced, so they stay (#50, #51, #54, #55). |
| Local checks first, CI as the backstop | An agent pays tokens for CI failures it finds late. The same script in a hook and in CI means most failures show at commit time, in context, for one retry. |
| The agent writes the files and commands; the user applies them | Changing repo settings is live and outward-facing. |

## Commits

Parent repo (`alextio/my-homelab`), squash-merged as one commit:

| Commit | What |
|---|---|
| `341b94f` | chore(github): enforce main's git rules with a ruleset (#18) |

The PR's branch commits, before the squash:

| Commit | What |
|---|---|
| `6c18049` | chore(github): add ruleset for main as code |
| `1f0216f` | chore(github): add merge settings as code |
| `e52cc21` | docs(agents): drop git rules the main ruleset enforces |

Done outside Git:

- The merge settings (`repo.json`) and the ruleset (`rulesets/main.json`,
  without `pr-body`) were applied to the live repo with `gh api`.
- Roadmap issues #48 to #52 were opened from the design note, and #54 and
  #55 from this write-up. #48 has a comment with the drift found in
  gotcha 6 and the command that fixes it.

## Still to do

- **Apply `pr-body` to the live ruleset, and decide on the classic branch
  protection.** `gh api --method PUT .../rulesets/28802271 --input
  .github/settings/rulesets/main.json`. #48
- **A script that applies the settings and checks for drift**, comparing
  only the keys the files set. #49
- **A fine-grained token for the agent**, without Administration or
  Secrets access. #50
- **A separate GitHub identity for the agent** with one required approval,
  so "never merge" is enforced. #51
- **The GitHub settings in OpenTofu**, once there's a second repo or drift
  keeps happening. #52
- **Required checks for 02 and 03**: make `ansible.yml` and `k8s.yml`
  always report, then require `lint`, `vault` and `validate`. #36
- **A Claude Code hook that blocks risky git and gh commands** (bare push,
  `--force`, `--no-verify`, merging through `gh api`). #54
- **The local git checks in CI**: pre-commit, every commit's message, and
  the PR's base branch, so `--no-verify` doesn't skip them. #55
