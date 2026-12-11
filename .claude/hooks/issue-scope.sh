#!/usr/bin/env bash
# UserPromptSubmit hook: in a linked worktree whose branch name carries an
# issue number (<type>/<N>-<slug>), remind Claude which issue this
# session is for. Claude Code adds this hook's stdout to the prompt's
# context. In the root checkout it prints nothing: sessions there share
# one branch, so the branch says nothing about this session (#105).
# The directory comes from the hook input's `cwd`, the session's current
# directory, which follows EnterWorktree; $CLAUDE_PROJECT_DIR stays at the
# directory the session started in. See docs/agents/issue-sessions.md.
set -uo pipefail

dir=$(jq -r '.cwd // empty' 2>/dev/null)
dir=${dir:-${CLAUDE_PROJECT_DIR:-.}}
git_dir=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || exit 0
common_dir=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
[[ $git_dir != "$common_dir" ]] || exit 0 # root checkout

branch=$(git -C "$dir" branch --show-current 2>/dev/null)
if [[ $branch =~ ^[a-z]+/([0-9]+)- ]]; then
  n=${BASH_REMATCH[1]}
  echo "This session is for issue #$n (branch $branch). If this prompt asks" \
    "for changes outside #$n's scope, say so and offer to open a new issue" \
    "instead (docs/agents/issue-sessions.md)."
fi
exit 0
