#!/usr/bin/env bash
# Prints the Molecule matrix for 02-ansible-rewrite as JSON,
# [{"role": ..., "scenario": ...}], keeping only the roles a change can
# affect. The ansible-rewrite workflow's `scenarios` job uses it, so a PR
# that touches a playbook or one role doesn't run all ~30 role scenarios.
#
# A role's scenarios run when, between $BASE and $AFTER:
#   - a file under roles/<role>/ changed (Markdown aside), or
#   - a role it uses changed, directly or through other roles: a
#     meta/main.yml dependency (`- role: uv`) or an include_role /
#     import_role (`name: release_install`) anywhere in its YAML, or
#   - a file every scenario uses changed: molecule/ (base.yml,
#     prepare.yml, requirements.yml), requirements.yml, ansible.cfg,
#     roles/shell/ (prepare.yml runs it), the workflow or this script.
# Changes elsewhere (playbooks/, inventory/, justfile, scripts/) run no
# scenarios: lint and the syntax check cover them.
#
# Every scenario runs when $BASE is empty or not in the checkout (a
# scheduled run, a new branch, a force-push that dropped the old head).
#
# Risk: a role can use another in a way this doesn't see (a role named
# in a variable, files read from another role's directory). A change to
# the used role then merges without the dependent role's test. The
# weekly scheduled run of the workflow tests everything to catch that.
#
# Needs a checkout with fetch-depth: 0, run from the repo root.
#
# Usage: BASE=<sha> AFTER=<sha> ci/molecule-matrix.sh
set -euo pipefail

dir=02-ansible-rewrite
base="${BASE:-}"
after="${AFTER:?AFTER must be set}"

# All scenarios, as "role scenario" lines.
scenarios() {
  local f role
  for f in "$dir"/roles/*/molecule/*/molecule.yml; do
    role=${f#"$dir"/roles/}
    role=${role%%/*}
    printf '%s %s\n' "$role" "$(basename "$(dirname "$f")")"
  done
}

# Prints the scenarios of the roles named on stdin (all of them for "*")
# as the JSON matrix.
to_matrix() {
  local roles
  roles=$(cat)
  scenarios | while read -r role scenario; do
    if [[ "$roles" == "*" ]] || grep -qxF "$role" <<<"$roles"; then
      printf '{"role":"%s","scenario":"%s"}\n' "$role" "$scenario"
    fi
  done | jq -sc .
}

if [[ -z "$base" ]] \
  || ! git cat-file -e "$base^{commit}" 2>/dev/null \
  || ! git cat-file -e "$after^{commit}" 2>/dev/null; then
  echo "no usable base commit ('$base'); testing every role" >&2
  echo "*" | to_matrix
  exit 0
fi

# Compare from where the two split, so a $BASE that is the tip of main
# (a PR just opened) doesn't count main's newer commits as changes.
base=$(git merge-base "$base" "$after")
changed=$(git diff --name-only "$base" "$after" -- \
  "$dir/" ":(exclude,glob)$dir/**/*.md" \
  .github/workflows/ansible-rewrite.yml ci/molecule-matrix.sh)
echo "changed since $base:" >&2
echo "${changed:-  (nothing)}" >&2

shared="^($dir/(molecule/|requirements\.yml$|ansible\.cfg$|roles/shell/)|\.github/workflows/ansible-rewrite\.yml$|ci/molecule-matrix\.sh$)"
if grep -qE "$shared" <<<"$changed"; then
  echo "a file every scenario uses changed; testing every role" >&2
  echo "*" | to_matrix
  exit 0
fi

# Roles with a changed file.
selected=$(sed -nE "s|^$dir/roles/([^/]+)/.*|\1|p" <<<"$changed" | sort -u)

# Add the roles that use a selected role, until nothing new turns up.
# Every role directory counts, with or without a scenario, so a chain
# like release_install -> uv -> python is followed. A false match (a
# task named like a role) only runs an extra test.
all_roles=$(find "$dir/roles" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
while :; do
  added=""
  for role in $all_roles; do
    grep -qxF "$role" <<<"$selected" && continue
    for dep in $selected; do
      if grep -rqsE "^[[:space:]]*(-[[:space:]]+)?(role|name):[[:space:]]*[\"']?${dep}[\"']?[[:space:]]*$" \
        --include='*.yml' --include='*.yaml' "$dir/roles/$role/"; then
        echo "$role uses $dep" >&2
        added+="$role"$'\n'
        break
      fi
    done
  done
  [[ -z "$added" ]] && break
  selected=$(printf '%s\n%s' "$selected" "$added" | sed '/^$/d' | sort -u)
done

echo "testing: ${selected:-(no roles)}" | tr '\n' ' ' >&2
echo >&2
printf '%s\n' "$selected" | sed '/^$/d' | to_matrix
