#!/usr/bin/env bash
# PreToolUse hook (Bash): the root checkout stays on main. Every session
# in it shares one working tree and one current branch, so a branch
# switch there moves every other session too. Work that will become a PR
# gets its own worktree. In the root checkout (git dir equals common
# dir), this blocks `git checkout -b/-B/--orphan/--detach`,
# `git switch -c/-C/--orphan/--detach` and `git checkout|switch <branch>`
# other than main. It allows file checkouts with `--`
# (`git checkout -- <file>`, `git checkout <ref> -- <file>`), `-p`, and
# everything in linked worktrees.
# A guardrail, not a boundary: `git -C`, scripts and the user's own
# terminal get around it. Exit 2 sends stderr back to Claude and blocks
# the call. See docs/agents/git.md and issue #105.
set -uo pipefail

input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
[[ -n $cmd ]] || exit 0
[[ $cmd =~ (checkout|switch) ]] || exit 0

dir=$(jq -r '.cwd // empty' <<<"$input")
dir=${dir:-${CLAUDE_PROJECT_DIR:-.}}
git_dir=$(git -C "$dir" rev-parse --path-format=absolute --git-dir 2>/dev/null) || exit 0
common_dir=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
[[ $git_dir == "$common_dir" ]] || exit 0 # linked worktree: its branch is its own

deny() {
  cat >&2 <<MSG
Blocked by .claude/hooks/root-on-main.sh: \`$1\` would $2
in the root checkout ($dir).
Sessions there share one working tree and one branch, so it stays on
main. Do this work in a worktree, before the first edit:
  git worktree add ../<repo>-<N> -b <type>/<N>-<slug> origin/main
then switch to it with the EnterWorktree tool and that path.
To restore files, use \`git checkout -- <file>\` or \`git restore <file>\`.
See docs/agents/git.md.
MSG
  exit 2
}

# One line per simple command: split on ; & | and newlines, and drop
# subshell parentheses and quotes. Rough, like the rest of the guardrail.
segments=$(tr ';&|()"'\''' '\n\n\n\n\n\n' <<<"$cmd")

while read -ra words; do
  # Find `git`, then skip its global options to reach the subcommand.
  i=0
  while ((i < ${#words[@]})) && [[ ${words[i]} != git ]]; do ((i++)); done
  ((i < ${#words[@]})) || continue
  ((i++))
  while ((i < ${#words[@]})); do
    case ${words[i]} in
      -C) continue 2 ;; # acts on another directory: out of scope
      -c | --git-dir | --work-tree | --namespace) ((i += 2)) ;;
      -*) ((i++)) ;;
      *) break ;;
    esac
  done
  sub=${words[i]:-}
  [[ $sub == checkout || $sub == switch ]] || continue
  rest=("${words[@]:i+1}")
  shown="git $sub ${rest[*]}"

  # `--` means paths follow: a file checkout, not a branch switch.
  [[ $sub == checkout && " ${rest[*]} " == *" -- "* ]] && continue

  for w in "${rest[@]}"; do
    case $w in
      -b | -B | -c | -C | --create | --force-create | --create=* | --force-create=* | -b* | -B* | -c* | -C*)
        deny "$shown" "create a branch" ;;
      --orphan | --orphan=* | --detach | -d)
        deny "$shown" "move HEAD off main" ;;
      -p | --patch) continue 2 ;; # picks hunks from a ref: a file checkout
      -) deny "$shown" "switch to the previous branch" ;;
      -*) ;;
      main) ;;
      *) deny "$shown" "switch to $w" ;;
    esac
  done
done <<<"$segments"
exit 0
