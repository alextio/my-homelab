#!/usr/bin/env bash
# PreToolUse hook (Bash): agents may merge PRs with `gh pr merge`
# (preferably `gh pr merge <n> --auto --squash`, after all checks pass)
# in the repos listed below, on PRs that are open, target main and were
# opened by the user's account from a branch in the same repo (a fork PR
# or someone else's can carry injected content). Three exceptions the
# user merges:
#   1. release PRs (release-please): merging one publishes;
#   2. merging through `gh api` (REST merge, mergePullRequest,
#      enablePullRequestAutoMerge, mergeBranch);
#   3. PRs that touch a path where merging deploys (see deploy_paths).
# A guardrail, not a boundary: the agent's token is the user's (admin).
# Exit 2 sends stderr back to Claude and blocks the call.
set -euo pipefail

# Repos agents may merge in.
repos=(alextio/my-homelab alextio/user_devtools)

# Block 3: paths where merging deploys (Argo CD syncs main), per repo.
# #98 replaces this blanket block with an impact check.
declare -A deploy_paths=(
  [alextio/my-homelab]='^03-argocd-kubernetes/'
)

cmd=$(jq -r '.tool_input.command // empty')
[[ -n $cmd ]] || exit 0
flat=$(tr '\n' ' ' <<<"$cmd")

deny() {
  cat >&2 <<MSG
Blocked by .claude/hooks/merge-gate.sh: $1.
Agents may merge their own open PRs to main (not from a fork) in
alextio/my-homelab and alextio/user_devtools, preferably with
\`gh pr merge <n> --auto --squash [--repo <owner>/<repo>]\` as the whole
command, after all checks pass. The user merges release PRs, PRs that
touch 03-argocd-kubernetes/ (merging deploys), and anything merged
through \`gh api\`. If this command only mentions \`gh pr merge\`
(a commit message, say), put that text in a file instead.
MSG
  exit 2
}

# Block 2: merging through the API: REST /pulls/<n>/merge and /merges,
# GraphQL mergePullRequest, enablePullRequestAutoMerge and mergeBranch.
if [[ $flat =~ (^|[^[:alnum:]_-])gh[[:space:]]+api([[:space:]]|$) ]] &&
  [[ $flat =~ /merges?([^[:alnum:]_]|$)|mergePullRequest|enablePullRequestAutoMerge|mergeBranch ]]; then
  deny "merging through \`gh api\`"
fi

[[ $flat =~ (^|[^[:alnum:]_-])gh[[:space:]]+pr[[:space:]]+merge([^[:alnum:]_-]|$) ]] || exit 0

# From here on the command must be a plain `gh pr merge`, so that
# splitting on whitespace parses it the way the shell will.
[[ $flat =~ [\;\&\|\<\>\$\`\(\)\{\}\"\'\\\*\?] ]] &&
  deny "\`gh pr merge\` must be the whole command, with no quoting or shell operators"
read -ra words <<<"$flat"
[[ ${words[0]} == gh && ${words[1]} == pr && ${words[2]} == merge ]] ||
  deny "\`gh pr merge\` must be the whole command"

pr='' repo='' disable=0 other=0
set -- "${words[@]:3}"
while (($#)); do
  case $1 in
    --disable-auto) disable=1 ;;
    --auto | --squash | -s | --delete-branch | -d) other=1 ;;
    --repo | -R) (($# > 1)) || deny "--repo needs a value"; repo=$2; shift ;;
    --repo=*) repo=${1#--repo=} ;;
    -*) deny "flag $1 isn't allowed; use --auto --squash [--repo <owner>/<repo>]" ;;
    *) [[ -z $pr && $1 =~ ^[0-9]+$ ]] || deny "give one PR by number"; pr=$1 ;;
  esac
  shift
done
[[ -n $pr ]] || deny "give the PR number"
# Turning auto-merge off merges nothing.
((disable && !other)) && exit 0

if [[ -z $repo ]]; then
  repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner) ||
    deny "can't tell which repo this is; pass --repo"
fi

[[ " ${repos[*]} " == *" $repo "* ]] || deny "agents don't merge in $repo"

me=$(gh api user --jq .login) || deny "can't read the authenticated user"
info=$(gh pr view "$pr" --repo "$repo" \
  --json author,isCrossRepository,baseRefName,headRefName,title,state) ||
  deny "can't read PR #$pr in $repo"

# Only the user's own PRs: a fork PR or one someone else opened can
# carry injected content.
[[ $(jq -r .state <<<"$info") == OPEN ]] || deny "PR #$pr isn't open"
[[ $(jq -r .author.login <<<"$info") == "$me" ]] ||
  deny "PR #$pr wasn't opened by $me"
[[ $(jq -r .isCrossRepository <<<"$info") == false ]] ||
  deny "PR #$pr comes from a fork"
[[ $(jq -r .baseRefName <<<"$info") == main ]] || deny "PR #$pr doesn't target main"

# Block 1: release PRs.
title=$(jq -r .title <<<"$info")
head=$(jq -r .headRefName <<<"$info")
if [[ $title =~ ^chore(\([^\)]*\))?:\ release\  || $head == release-please--* ]]; then
  deny "PR #$pr is a release PR; merging it publishes, so the user merges it"
fi

# Block 3: PRs that touch a path where merging deploys. Every changed
# path counts, and the old path of a rename.
if [[ -v deploy_paths[$repo] ]]; then
  files=$(gh api --paginate "repos/$repo/pulls/$pr/files" \
    --jq '.[] | .filename, (.previous_filename // empty)') ||
    deny "can't list the files PR #$pr changes"
  bad=$(grep -E "${deploy_paths[$repo]}" <<<"$files" || true)
  [[ -z $bad ]] ||
    deny "PR #$pr touches paths where merging deploys: $(tr '\n' ' ' <<<"$bad")"
fi

exit 0
