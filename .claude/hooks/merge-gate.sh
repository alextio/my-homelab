#!/usr/bin/env bash
# PreToolUse hook (Bash): the only way an agent may merge is
# `gh pr merge <n> --auto --squash` (GitHub merges once the required
# checks pass), and only on a PR from an orchestrated run
# (docs/agents/orchestrating.md). Merging through `gh api` is denied.
# A guardrail, not a boundary: the agent's token is the user's (admin).
# Exit 2 sends stderr back to Claude and blocks the call.
set -euo pipefail

# Issues an orchestrated run may auto-merge PRs for (in alextio/my-homelab).
# Empty it, or revert the change that added this hook, to end the run.
issues=(70 71 72 73 74)

# Repos the agent may auto-merge in, and the paths a PR there must not
# touch. In homelab, 03 deploys on merge and .github/ and .claude/ hold
# the guardrails. In user_devtools, .github/ holds its CI and release
# workflows, which #72 and #73 add.
declare -A protected=(
  [alextio/my-homelab]='^(03-argocd-kubernetes|\.github|\.claude)/'
  [alextio/user_devtools]='^\.claude/'
)

cmd=$(jq -r '.tool_input.command // empty')
[[ -n $cmd ]] || exit 0
flat=$(tr '\n' ' ' <<<"$cmd")

deny() {
  cat >&2 <<MSG
Blocked by .claude/hooks/merge-gate.sh: $1.
Agents don't merge PRs; the user does. The one exception is the
orchestrator of an orchestrated run, with exactly
\`gh pr merge <n> --auto --squash [--repo <owner>/<repo>]\` as the whole
command (docs/agents/orchestrating.md). \`gh pr merge <n> --disable-auto\`
is allowed too. If this command only mentions
\`gh pr merge\` (a commit message, say), put that text in a file instead.
MSG
  exit 2
}

# Merging through the API: REST /pulls/<n>/merge and /merges, GraphQL
# mergePullRequest, enablePullRequestAutoMerge and mergeBranch.
if [[ $flat =~ (^|[^[:alnum:]_-])gh[[:space:]]+api([[:space:]]|$) ]] &&
  [[ $flat =~ /merges?([^[:alnum:]_]|$)|mergePullRequest|enablePullRequestAutoMerge|mergeBranch ]]; then
  deny "merging through \`gh api\`"
fi

[[ $flat =~ (^|[^[:alnum:]_-])gh[[:space:]]+pr[[:space:]]+merge([^[:alnum:]_-]|$) ]] || exit 0

# From here on the command must be exactly the allowed form, so that
# splitting on whitespace parses it the way the shell will.
[[ $flat =~ [\;\&\|\<\>\$\`\(\)\{\}\"\'\\\*\?] ]] &&
  deny "\`gh pr merge\` must be the whole command, with no quoting or shell operators"
read -ra words <<<"$flat"
[[ ${words[0]} == gh && ${words[1]} == pr && ${words[2]} == merge ]] ||
  deny "\`gh pr merge\` must be the whole command"

pr='' repo='' auto=0 squash=0 disable=0
set -- "${words[@]:3}"
while (($#)); do
  case $1 in
    --auto) auto=1 ;;
    --disable-auto) disable=1 ;;
    --squash | -s) squash=1 ;;
    --repo | -R) (($# > 1)) || deny "--repo needs a value"; repo=$2; shift ;;
    --repo=*) repo=${1#--repo=} ;;
    -*) deny "flag $1 isn't allowed" ;;
    *) [[ -z $pr && $1 =~ ^[0-9]+$ ]] || deny "give one PR by number"; pr=$1 ;;
  esac
  shift
done
[[ -n $pr ]] || deny "give the PR number"
# Turning auto-merge off merges nothing.
((disable && !auto && !squash)) && exit 0
((auto && squash)) || deny "only \`--auto --squash\` is allowed"
((${#issues[@]})) || deny "no orchestrated run is active (the issue list is empty)"

if [[ -z $repo ]]; then
  repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner) ||
    deny "can't tell which repo this is; pass --repo"
fi
[[ -v protected[$repo] ]] || deny "auto-merge isn't allowed in $repo"

me=$(gh api user --jq .login) || deny "can't read the authenticated user"
info=$(gh pr view "$pr" --repo "$repo" \
  --json author,isCrossRepository,baseRefName,headRefName,title,state,closingIssuesReferences) ||
  deny "can't read PR #$pr in $repo"

[[ $(jq -r .state <<<"$info") == OPEN ]] || deny "PR #$pr isn't open"
[[ $(jq -r .author.login <<<"$info") == "$me" ]] ||
  deny "PR #$pr wasn't opened by $me"
[[ $(jq -r .isCrossRepository <<<"$info") == false ]] ||
  deny "PR #$pr comes from a fork"
[[ $(jq -r .baseRefName <<<"$info") == main ]] || deny "PR #$pr doesn't target main"

title=$(jq -r .title <<<"$info")
head=$(jq -r .headRefName <<<"$info")
if [[ $title =~ ^chore(\([^\)]*\))?:\ release\  || $head == release-please--* ]]; then
  deny "PR #$pr is a release PR; merging it publishes, so the user merges it"
fi

closes=$(jq -r '.closingIssuesReferences[].url' <<<"$info")
ok=0
for n in "${issues[@]}"; do
  grep -qx "https://github.com/alextio/my-homelab/issues/$n" <<<"$closes" && ok=1
done
((ok)) || deny "PR #$pr doesn't close one of alextio/my-homelab#${issues[*]}"

# Every changed path, and the old path of a rename.
files=$(gh api --paginate "repos/$repo/pulls/$pr/files" \
  --jq '.[] | .filename, (.previous_filename // empty)') ||
  deny "can't list the files PR #$pr changes"
bad=$(grep -E "${protected[$repo]}" <<<"$files" || true)
[[ -z $bad ]] || deny "PR #$pr touches protected paths: $(tr '\n' ' ' <<<"$bad")"

exit 0
