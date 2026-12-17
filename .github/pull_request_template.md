## Issue

<!-- One of: "Closes #N" (merging closes it), "Part of #N", or "No issue: <why>". The pr-body check requires it. -->

## Why

<!-- The problem or goal. The diff shows what changed; say why. -->

## What

<!-- The changes, briefly. -->

## Verified

<!--
Paste what you checked locally:
- 01-opentofu: the `tofu plan` summary (Plan: N to add, N to change, N to destroy) and any replace/destroy lines.
- .devcontainer: that `devcontainer up` succeeded.
- 02-ansible: `just check <playbook> <host>` (`--check --diff`) output for the hosts the change affects. CI has no LAN access or vault password, so it never runs a play.
- 03-argocd-kubernetes: a summary of the rendered manifest diff (`03-argocd-kubernetes/ci/diff.sh`; the `diff` job also posts it). Merging deploys.
-->
