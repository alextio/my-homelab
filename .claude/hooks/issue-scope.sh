#!/usr/bin/env bash
# UserPromptSubmit hook: if the branch name carries an issue number
# (<type>/<N>-<slug>), remind Claude which issue this session is for.
# Claude Code adds this hook's stdout to the prompt's context.
# See docs/agents/issue-sessions.md.
set -euo pipefail
branch=$(git branch --show-current 2>/dev/null || true)
if [[ $branch =~ ^[a-z]+/([0-9]+)- ]]; then
  n=${BASH_REMATCH[1]}
  echo "This session is for issue #$n (branch $branch). If this prompt asks" \
    "for changes outside #$n's scope, say so and offer to open a new issue" \
    "instead (docs/agents/issue-sessions.md)."
fi
exit 0
