#!/usr/bin/env bash
# Render a base ref and the working tree, and print the manifest diff.
# Both sides are rendered with this checkout's ci/render.py, so a change to
# the renderer itself doesn't show up as a manifest diff.
#
# Usage: 03-argocd-kubernetes/ci/diff.sh [base-ref]   (default: origin/main)
set -euo pipefail
base=${1:-origin/main}
root=$(git rev-parse --show-toplevel)
renderer="$(cd "$(dirname "$0")" && pwd)/render.py"
work=$(mktemp -d)
trap 'git -C "$root" worktree remove --force "$work/base-src" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

git -C "$root" worktree add -q --detach "$work/base-src" "$base"
render() {  # render <src> <out>; quiet unless it fails
  python3 "$renderer" --repo-root "$1" --out "$2" >"$work/log" 2>&1 \
    || { echo "rendering $1 failed:" >&2; cat "$work/log" >&2; exit 1; }
}
# A base from before the monorepo has no chart here; diff against nothing.
if [ -f "$work/base-src/03-argocd-kubernetes/manifests/Chart.yaml" ]; then
  render "$work/base-src" "$work/base"
else
  mkdir -p "$work/base"
fi
render "$root" "$work/head"

cd "$work"
diff -ruN base head || true
