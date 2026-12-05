#!/usr/bin/env bash
# docs/plan/ holds design notes only; the roadmap is GitHub issues.
# Fails if a roadmap file comes back, or a design note has no
# "Issue: #N" line linking it to its issue.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
fail=0
if [[ -e docs/plan/README.md ]]; then
  echo "docs/plan/README.md: the roadmap is GitHub issues now (docs/plan/AGENTS.md)" >&2
  fail=1
fi
for f in docs/plan/*.md; do
  [[ $f == docs/plan/AGENTS.md || $f == docs/plan/README.md ]] && continue
  if ! grep -Eq '^Issue: #[0-9]+' "$f"; then
    echo "$f: needs an 'Issue: #N' line under the title (docs/plan/AGENTS.md)" >&2
    fail=1
  fi
done
exit "$fail"
