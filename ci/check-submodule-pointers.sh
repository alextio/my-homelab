#!/usr/bin/env bash
# pre-push hook: each submodule pointer the push changes must name a commit
# that's already on that submodule's main. PRs are squash-merged, so a
# commit from a submodule PR branch never reaches main and the pointer
# would dangle once the branch is deleted.
set -euo pipefail

to="${PRE_COMMIT_TO_REF:-HEAD}"
git fetch -q origin main

status=0
while read -r _ path; do
  # Only pointers this push changes relative to origin/main.
  if git diff --quiet origin/main "$to" -- "$path"; then
    continue
  fi
  sha="$(git ls-tree "$to" -- "$path" | awk '{print $3}')"
  if ! git -C "$path" fetch -q origin main; then
    echo "$path: can't fetch its origin/main (is the submodule checked out?)" >&2
    status=1
    continue
  fi
  if ! git -C "$path" merge-base --is-ancestor "$sha" origin/main 2>/dev/null; then
    echo "$path: pointer $sha is not on $path's main." >&2
    echo "  Merge the submodule PR first, then point at the squashed commit on main." >&2
    status=1
  fi
done < <(git config -f .gitmodules --get-regexp '^submodule\..*\.path$')

exit "$status"
