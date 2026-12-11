#!/usr/bin/env bash
# SessionStart hook (startup|clear): keep the root checkout's main up to
# date, so new worktrees don't start from a stale main. On main with a
# clean tree it fast-forwards to origin/main. On any other branch, or
# with uncommitted changes, it warns and leaves the checkout alone:
# sessions there share one working tree, and stashing or switching would
# pull the ground out from under another session (#105). Linked worktrees
# are left alone. Claude Code adds this hook's stdout to the session's
# context. It never blocks a session: it always exits 0, and it never
# stashes, switches, deletes branches, resets or pushes.
# See docs/agents/issue-sessions.md and issues #88 and #105.
set -uo pipefail

say() { echo "main-branch hook: $*"; }
# Git's error output on one line, without its "hint:" lines.
oneline() { grep -v '^hint:' <<<"$1" | tr '\n' ' '; }

cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

git_dir=$(git rev-parse --path-format=absolute --git-dir 2>/dev/null) || exit 0
common_dir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
if [[ $git_dir != "$common_dir" ]]; then
  exit 0 # linked worktree: its branch is its own business
fi

if ! err=$(GIT_TERMINAL_PROMPT=0 timeout 10 git fetch -q origin main 2>&1); then
  say "WARNING: 'git fetch origin main' failed (offline?); using the last" \
    "fetched origin/main. $(oneline "$err")"
fi

branch=$(git branch --show-current 2>/dev/null)
head=$(git rev-parse --short HEAD 2>/dev/null)

tracked_dirty() {
  ! git diff --quiet 2>/dev/null || ! git diff --cached --quiet 2>/dev/null
}

# Sessions in the root checkout share its working tree and branch, so
# another session may be working on whatever is checked out: warn, but
# never stash or switch it out from under that session.
if [[ $branch != main ]]; then
  if [[ -n $branch ]]; then left="branch $branch"; else left="detached HEAD at $head"; fi
  say "WARNING: the root checkout is on $left, not main. Left it alone" \
    "(no stash, no switch): another session may be working on it. The" \
    "root checkout stays on main; work that will become a PR goes in a" \
    "worktree (docs/agents/issue-sessions.md). Don't edit files here" \
    "until the user has moved that work to a worktree and switched back" \
    "to main."
  exit 0
fi
if tracked_dirty; then
  say "WARNING: main has uncommitted tracked changes; left them alone and" \
    "didn't fast-forward. Another session may be editing here. Start new" \
    "work in a worktree (docs/agents/issue-sessions.md)."
  exit 0
fi

if ! git rev-parse -q --verify origin/main >/dev/null; then
  say "WARNING: origin/main doesn't exist locally; main not updated."
  exit 0
fi

before=$(git rev-parse HEAD)
if ! err=$(git merge -q --ff-only origin/main 2>&1); then
  say "WARNING: couldn't fast-forward main to origin/main (main has" \
    "diverged, or local changes would be overwritten); left main as it" \
    "is. $(oneline "$err")"
  exit 0
fi
after=$(git rev-parse HEAD)
if [[ $before != "$after" ]]; then
  say "fast-forwarded main to origin/main ($(git rev-parse --short HEAD))."
else
  say "main is up to date with origin/main ($(git rev-parse --short HEAD))."
fi
exit 0
