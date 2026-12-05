#!/usr/bin/env bash
# Prints "true" if the push being tested changed any of the given git
# pathspecs, "false" if it didn't. A workflow's `changes` job uses it to
# skip its other jobs on pushes that don't touch their directory.
#
# A `pull_request` paths filter can't do this: GitHub checks it against
# the whole PR diff, so once a PR touches a directory, every later push
# runs that directory's CI, even one that only merges docs from main.
#
# Compares $BEFORE (github.event.before) with $AFTER (the PR head, or the
# pushed commit on main). When there is no usable $BEFORE (a PR was just
# opened or reopened, a branch is new, a force-push dropped the old head)
# or a commit isn't in the checkout, prints "true": test everything.
# Needs a checkout with fetch-depth: 0, run from the repo root.
#
# Usage: BEFORE=<sha> AFTER=<sha> ci/changed-since-push.sh <pathspec>...
set -euo pipefail

if (($# == 0)); then
  echo "usage: BEFORE=<sha> AFTER=<sha> $0 <pathspec>..." >&2
  exit 2
fi

before="${BEFORE:-}"
after="${AFTER:?AFTER must be set}"

if [[ -z "$before" ]] \
  || ! git cat-file -e "$before^{commit}" 2>/dev/null \
  || ! git cat-file -e "$after^{commit}" 2>/dev/null; then
  echo "no usable base commit ('$before'); treating everything as changed" >&2
  echo true
  exit 0
fi

changed="$(git diff --name-only "$before" "$after" -- "$@")"
if [[ -n "$changed" ]]; then
  echo "changed since $before:" >&2
  echo "$changed" >&2
  echo true
else
  echo "nothing matching changed since $before" >&2
  echo false
fi
