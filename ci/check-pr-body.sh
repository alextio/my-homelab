#!/usr/bin/env bash
# A PR names the issue it works on, so merging it closes or updates the
# roadmap. Accepts "Closes|Fixes|Resolves #N", "Part of #N", or
# "No issue: <reason>" for changes no roadmap item covers.
# Usage: check-pr-body.sh <file with the PR body>
set -euo pipefail
# Drop HTML comments, so the template's hint text doesn't count.
body=$(perl -0pe 's/<!--.*?-->//gs' "$1")
if grep -Eiq '\b(close[sd]?|fix(e[sd])?|resolve[sd]?) #[0-9]+|\bpart of #[0-9]+|^no issue: *[^ ]' <<<"$body"; then
  exit 0
fi
cat >&2 <<'MSG'
The PR body names no issue. Add one of these lines under "## Issue":
  Closes #N        the PR finishes the issue (merging closes it)
  Part of #N       the PR does some of it
  No issue: <why>  nothing on the roadmap covers this change
MSG
exit 1
