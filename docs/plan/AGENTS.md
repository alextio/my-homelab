# Agent Instructions — docs/plan

The roadmap is [GitHub issues](https://github.com/alextio/my-homelab/issues).
This folder holds design notes for the items that need one.
[docs/journey/](../journey/) records work that is done.

## Issues

- **Labels:** exactly one horizon: `now` (being worked on, or next up),
  `next` (decided, not started), `later` (ideas, or waiting on something),
  `housekeeping` (merges, cleanups and checks left over from past work).
  Add `blocked` when it waits on hardware or another issue, and an
  `area:*` label when one fits.
- **Body:** the sections in `.github/ISSUE_TEMPLATE/roadmap.md`: what and
  why, the design note if there is one, and the journey write-up it came
  from. Keep any `TODO(...)` tag and file path from the code. Say what a
  blocked item waits on (`Waits on #N.`).
- **Which repo:** an issue that only changes
  [alextio/user_devtools](https://github.com/alextio/user_devtools) goes
  in that repo. This repo tracks only work that also changes the homelab,
  such as bumping the collection pin or a change across both repos.
- **You may open, label, comment on and close issues without asking.**
  A PR with `Closes #N` is the normal way to close one. Closing by hand
  is fine (an issue finished by a PR in another repo, or not wanted),
  with a comment that says why.
- **Facts come from the repo and cluster, not memory.** Before opening an
  issue from a journey write-up, check it is still open (branch unmerged,
  TODO still in the code) and not already an issue (`gh issue list
  --search`).
- No secrets in issues: they are public.

## Pull requests

Every PR names its issue under `## Issue`: `Closes #N`, `Part of #N`, or
`No issue: <why>`. The `pr-body` workflow checks it.

## Design notes

A **`<topic>.md`** for an item that needs one (several options, a security
trade-off, open questions). Most don't. Name it by topic in kebab case,
with no date or number. `ci/check-plan-dir.sh` (pre-commit) fails if a
note has no `Issue:` line, or if a roadmap file comes back.

Sections, in this order:

1. **`# <Title>`**, then `Issue: #N`, `Status: idea | planned | in
   progress`, and `Depends on:` (other issues, hardware), if anything.
2. **`## Why`**: the problem and what it costs to leave it.
3. **`## Options`**: each option with its trade-offs; mark the preferred one.
4. **`## Security`**: what becomes reachable, who gets access, where secrets
   live, blast radius (see the root [AGENTS.md](../../AGENTS.md)). Write
   "none" only if you checked.
5. **`## Open questions`**.

The note records decisions, not progress. Progress lives in the issues.

### From note to work

A design session ends when the note is decided. Don't start
implementing in the same session (see
[../agents/issue-sessions.md](../agents/issue-sessions.md)):

- If the work fits in one session and one PR, the note's issue is the
  work item.
- Otherwise split it into **phase issues**, each one session and one PR.
  Make them sub-issues of the note's issue. Each body links the section
  it implements (`docs/plan/<topic>.md#<section>`) and says what is in
  and out of scope. A phase PR says `Closes #<phase>`.

Delete the note in the PR that closes the last open issue for it (the
note's own issue, or its last phase issue: that PR also says
`Closes #<parent>`). The journey report carries the reasoning from then
on.

## Rules

- Don't commit unless asked. Commit messages follow
  [../agents/git.md](../agents/git.md).
