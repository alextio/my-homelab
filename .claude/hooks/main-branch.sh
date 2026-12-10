#!/usr/bin/env bash
# SessionStart hook (startup|clear): put a session in the root checkout on
# an up-to-date main, so new work doesn't start from a stale or merged
# branch. Linked worktrees are left alone. Claude Code adds this hook's
# stdout to the session's context. It never blocks a session: it always
# exits 0, and it never deletes branches, resets or pushes.
# See docs/agents/issue-sessions.md and issue #88.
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

if [[ $branch != main ]]; then
  if [[ -n $branch ]]; then
    left="branch $branch"
    back="git switch $branch"
  else
    left="detached HEAD at $head"
    back="git switch --detach $head"
  fi

  op=""
  for f in MERGE_HEAD rebase-merge rebase-apply CHERRY_PICK_HEAD REVERT_HEAD; do
    if [[ -e $(git rev-parse --git-path "$f") ]]; then op=$f; break; fi
  done
  conflicts=$(git diff --name-only --diff-filter=U 2>/dev/null)
  if [[ -n $op || -n $conflicts ]]; then
    say "WARNING: stayed on $left: a merge, rebase or cherry-pick is in" \
      "progress${op:+ ($op)} or files are conflicted. Didn't stash or" \
      "switch to main. Finish or abort it first."
    exit 0
  fi

  stashed=""
  if tracked_dirty; then
    msg="main-branch hook at $(date -u +%Y-%m-%dT%H:%MZ)"
    if ! err=$(git stash push -q -m "$msg" 2>&1); then
      say "WARNING: stayed on $left: 'git stash push' of its tracked" \
        "changes failed: $(oneline "$err")"
      exit 0
    fi
    stashed=1
    say "stashed tracked changes on $left as \"$msg\" (untracked files" \
      "were left in place)."
  fi

  if ! err=$(git switch -q main 2>&1); then
    say "WARNING: stayed on $left: 'git switch main' failed:" \
      "$(oneline "$err")"
    [[ -n $stashed ]] && say "To restore the stashed changes here: git stash pop"
    exit 0
  fi
  say "switched to main from $left."
  if [[ -n $stashed ]]; then
    say "To go back to that work: $back && git stash pop"
  fi
elif tracked_dirty; then
  say "on main with uncommitted tracked changes; not stashing them."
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
