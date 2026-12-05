#!/usr/bin/env bash
# Every bullet under "## Still to do" in a journey report links the issue
# that tracks it (#N or an issues URL), so follow-ups land in the roadmap.
# Reports dated before 20261206 predate the rule and are skipped.
# Usage: check-journey-todo.sh <file>...
set -euo pipefail
fail=0
for f in "$@"; do
  base=${f##*/}
  [[ $base =~ ^([0-9]{8})- ]] || continue
  (( BASH_REMATCH[1] >= 20261206 )) || continue
  # Top-level bullets in the section, joined with their continuation lines.
  missing=$(awk '
    /^## / { in_todo = ($0 ~ /^## Still to do/); next }
    !in_todo { next }
    /^[-*] / { if (item != "") print item; item = $0; next }
    /^[[:space:]]+[^[:space:]]/ && item != "" { item = item " " $0; next }
    /^[[:space:]]*$/ { if (item != "") print item; item = ""; next }
    END { if (item != "") print item }
  ' "$f" | grep -Ev '#[0-9]+|/issues/[0-9]+' || true)
  if [[ -n $missing ]]; then
    echo "$f: these 'Still to do' items link no issue (open one, then add #N):" >&2
    printf '%s\n' "$missing" | cut -c1-100 | sed 's/^/  /' >&2
    fail=1
  fi
done
exit "$fail"
