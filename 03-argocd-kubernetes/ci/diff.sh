#!/usr/bin/env bash
# Render a base ref and the working tree, and print the manifest diff.
# Both sides are rendered with this checkout's ci/render.py, so a change to
# the renderer itself doesn't show up as a manifest diff.
#
# Usage: ci/diff.sh [base-ref] [keep-dir]   (default: origin/main)
# With keep-dir, also leaves the renders in <keep-dir>/base and
# <keep-dir>/head (ci/impact.py reads them).
set -euo pipefail
base=${1:-origin/main}
keep=${2:-}
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
sub=$(basename "$(dirname "$here")")   # 03-argocd-kubernetes
work=$(mktemp -d)
trap 'git -C "$root" worktree remove --force "$work/base-src" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

git -C "$root" worktree add -q --detach "$work/base-src" "$base"
render() {  # render <src> <out>; quiet unless it fails
  python3 "$here/render.py" --repo-root "$1" --out "$2" >"$work/log" 2>&1 \
    || { echo "rendering $1 failed:" >&2; cat "$work/log" >&2; exit 1; }
}
# A base from before $sub was in this repo has nothing to render.
if [ -d "$work/base-src/$sub/manifests" ]; then
  render "$work/base-src" "$work/base"
else
  mkdir -p "$work/base"
fi
render "$root" "$work/head"
if [ -n "$keep" ]; then
  mkdir -p "$keep"
  rm -rf "$keep/base" "$keep/head"
  cp -R "$work/base" "$work/head" "$keep/"
fi

cd "$work"
diff -ruN base head || true
