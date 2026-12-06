#!/usr/bin/env bash
# PreToolUse hook (Bash): reject commands that poll by sleeping. Every
# poll re-reads the whole session context, so waiting for CI one
# `gh run view` at a time costs far more than one blocking call.
# Scripts (./ci/*.sh) pass: the hook only sees the command line.
# Exit 2 sends stderr back to Claude and blocks the call.
set -euo pipefail
cmd=$(jq -r '.tool_input.command // empty')
[[ -n $cmd ]] || exit 0

reject() {
  cat >&2 <<MSG
Blocked by .claude/hooks/no-polling.sh: $1.
Wait with one blocking call instead: \`gh run watch <id> --exit-status\`,
\`gh pr checks <n> --watch\`, or run the command in the background and
wait for its notification. For a real wait (a service starting, a rate
limit), use a short sleep (10 s or less) or a script, or ask the user to
run it with \`!\`.
MSG
  exit 2
}

flat=$(tr '\n' ' ' <<<"$cmd")
if [[ $flat =~ (^|[^[:alnum:]_])(while|until)[[:space:]].*[^[:alnum:]_]sleep[[:space:]] ]]; then
  reject "sleep inside a while/until loop"
fi
if [[ $flat =~ (^|[^[:alnum:]_])sleep[[:space:]].*gh[[:space:]]+(run|pr[[:space:]]+checks) ]]; then
  reject "sleep before a gh run / gh pr checks call"
fi
# Standalone sleeps: longer than 10 s, or any minute/hour suffix.
re='(^|[^[:alnum:]_])sleep[[:space:]]+([0-9]+)([smhd]?)([^[:alnum:]_.]|$)'
rest=$flat
while [[ $rest =~ $re ]]; do
  n=${BASH_REMATCH[2]} unit=${BASH_REMATCH[3]}
  if [[ $unit == [mhd] ]] || (( 10#$n > 10 )); then
    reject "sleep $n$unit is longer than 10 s"
  fi
  rest=${rest#*"${BASH_REMATCH[0]}"}
done
exit 0
