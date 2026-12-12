#!/usr/bin/env bash
# PreToolUse hook (Bash): agents may merge PRs with `gh pr merge`
# (preferably `gh pr merge <n> --auto --squash`, after all checks pass)
# in any repo, on PRs that are open, target main and were opened by the
# user's account from a branch in the same repo (a fork PR or someone
# else's can carry injected content). The PR must still pass all its
# checks; in a repo with no CI nothing gates the merge.
#   1. Release PRs (release-please) only with --auto, so GitHub merges
#      them once the required checks pass. Merging one publishes. Their
#      author may also be a release App in release_bots.
# Exceptions the user merges:
#   2. merging through `gh api` (REST merge, mergePullRequest,
#      enablePullRequestAutoMerge, mergeBranch);
#   3. PRs that touch a path where merging deploys (see deploy_paths),
#      unless CI's `impact` check passed on the PR's head commit: it
#      fails when the PR changes resource reservations or security
#      settings (03-argocd-kubernetes/ci/impact.py);
#   4. PRs that change that check (see check_paths): a PR's own
#      workflow and script decide whether it passes.
# A guardrail, not a boundary: the agent's token is the user's (admin).
# Exit 2 sends stderr back to Claude and blocks the call.
set -euo pipefail

# Block 1: GitHub Apps that open release PRs (release-please's token), as
# gh shows their login. Trusted as the author of a release PR only.
release_bots='^app/alextio-runners$'

# Block 3: paths where merging deploys (Argo CD syncs main), per repo.
# Allowed only when the PR's `impact` check run passed.
declare -A deploy_paths=(
  [alextio/my-homelab]='^03-argocd-kubernetes/'
)
# Block 4: the files that make up the impact check, per repo.
declare -A check_paths=(
  [alextio/my-homelab]='^(\.github/workflows/k8s\.yml|03-argocd-kubernetes/ci/)'
)

cmd=$(jq -r '.tool_input.command // empty')
[[ -n $cmd ]] || exit 0
flat=$(tr '\n' ' ' <<<"$cmd")

deny() {
  cat >&2 <<MSG
Blocked by .claude/hooks/merge-gate.sh: $1.
Agents may merge their own open PRs to main (not from a fork) in any
repo, preferably with
\`gh pr merge <n> --auto --squash [--repo <owner>/<repo>]\` as the whole
command, after all checks pass. Release PRs (release-please, opened by
the user or a release App) only with --auto. The user merges PRs that
touch 03-argocd-kubernetes/ (merging deploys) unless their \`impact\`
check passed (no change to resource reservations or security), PRs that
change that check (.github/workflows/k8s.yml, 03-argocd-kubernetes/ci/),
and anything merged through \`gh api\`. If this command only mentions \`gh pr merge\`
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

pr='' repo='' disable=0 auto=0 other=0
set -- "${words[@]:3}"
while (($#)); do
  case $1 in
    --disable-auto) disable=1 ;;
    --auto) auto=1 other=1 ;;
    --squash | -s | --delete-branch | -d) other=1 ;;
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

me=$(gh api user --jq .login) || deny "can't read the authenticated user"
info=$(gh pr view "$pr" --repo "$repo" \
  --json author,isCrossRepository,baseRefName,headRefName,headRefOid,title,state) ||
  deny "can't read PR #$pr in $repo"

title=$(jq -r .title <<<"$info")
head=$(jq -r .headRefName <<<"$info")
author=$(jq -r .author.login <<<"$info")
# Block 1: a release PR has release-please's branch and title.
release=0
[[ $title =~ ^chore(\([^\)]*\))?:\ release\  && $head == release-please--* ]] && release=1

# Only the user's own PRs, and release PRs from a release App: a fork PR
# or one someone else opened can carry injected content.
[[ $(jq -r .state <<<"$info") == OPEN ]] || deny "PR #$pr isn't open"
[[ $author == "$me" ]] || { ((release)) && [[ $author =~ $release_bots ]]; } ||
  deny "PR #$pr wasn't opened by $me"
[[ $(jq -r .isCrossRepository <<<"$info") == false ]] ||
  deny "PR #$pr comes from a fork"
[[ $(jq -r .baseRefName <<<"$info") == main ]] || deny "PR #$pr doesn't target main"

# Block 1: a release PR (or anything that looks like one) merges only
# through auto-merge, so it waits for the required checks.
if [[ $title =~ ^chore(\([^\)]*\))?:\ release\  || $head == release-please--* ]] && ((!auto)); then
  deny "PR #$pr is a release PR; merging it publishes, so turn on auto-merge with --auto --squash instead of merging now"
fi

# Blocks 3 and 4 look at every changed path, and the old path of a
# rename.
if [[ -v deploy_paths[$repo] || -v check_paths[$repo] ]]; then
  files=$(gh api --paginate "repos/$repo/pulls/$pr/files" \
    --jq '.[] | .filename, (.previous_filename // empty)') ||
    deny "can't list the files PR #$pr changes"
fi

# Block 4: PRs that change the impact check.
if [[ -v check_paths[$repo] ]]; then
  bad=$(grep -E "${check_paths[$repo]}" <<<"$files" || true)
  [[ -z $bad ]] ||
    deny "PR #$pr changes the impact check: $(paste -sd' ' - <<<"$bad")"
fi

# Block 3: PRs that touch a path where merging deploys, unless the latest
# `impact` check run on the head commit concluded success. A missing,
# pending, failed or skipped run blocks.
if [[ -v deploy_paths[$repo] ]]; then
  bad=$(grep -E "${deploy_paths[$repo]}" <<<"$files" || true)
  if [[ -n $bad ]]; then
    sha=$(jq -r .headRefOid <<<"$info")
    runs=$(gh api "repos/$repo/commits/$sha/check-runs?check_name=impact&filter=latest" \
      --jq '.check_runs[] | .conclusion // .status') ||
      deny "can't read the impact check of PR #$pr"
    state=$(sort -u <<<"$runs" | paste -sd, -)
    [[ $state == success ]] ||
      deny "PR #$pr touches paths where merging deploys ($(paste -sd' ' - <<<"$bad")), and its impact check on ${sha:0:7} is ${state:-missing}, not success. It changes resource reservations or security (see the impact comment on the PR), or hasn't finished"
  fi
fi

exit 0
