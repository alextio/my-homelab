# Agent Instructions — docs/plan

The roadmap is [GitHub issues](https://github.com/alextio/my-homelab/issues).
This folder holds design notes for the few items that need one.
[docs/journey/](../journey/) records work that is done.

How to write issues, designs and phase issues is in the shared
`file-an-issue` and `plan-a-feature` skills. What is specific here:

- **Issues** use the sections in `.github/ISSUE_TEMPLATE/roadmap.md`.
  "From" links the journey write-up an item came from. Check that the
  item is still open in the repo or the cluster before you file it.
- **Which repo:** an issue that only changes
  [alextio/devtools](https://github.com/alextio/devtools) goes in that
  repo. This repo tracks only work that also changes the homelab, such as
  bumping a collection pin or a change across both repos.
- **Decisions go in the issue.** Write a note only when `plan-a-feature`
  says it needs one. It starts with `# <Title>`, `Issue: #N`, `Status:`
  and, if anything, `Depends on:` (other issues, hardware).
  `ci/check-plan-dir.sh` (pre-commit) fails if a note has no `Issue:`
  line, or if a roadmap file comes back.
- **Delete the note** in the PR that closes the last open issue for it.
  The journey report carries the reasoning from then on.
