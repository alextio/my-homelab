# Agent Instructions — homelab

This repo provisions a Proxmox homelab using **OpenTofu** with a GitOps workflow (Argo CD). See [ARCHITECTURE.md](ARCHITECTURE.md) for the repository layout.

This file is a table of contents. Read the file for a topic before working on it.

## Hard rules

- Never commit secrets: `.env` files, API tokens, SSH private keys, files with real credentials.
- You may merge your own PRs in any repo (`gh pr merge <n> --auto --squash`, after all checks pass; a repo with no CI has nothing gating the merge), except release PRs, PRs that touch `03-argocd-kubernetes/` (merging deploys) unless their `impact` check passed, PRs that change that check, and merging through `gh api`: the user merges those ([docs/agents/git.md](docs/agents/git.md)).
- Never run anything against live infrastructure (`tofu apply`, playbooks without `--check`) without explicit confirmation in this session.
- The root checkout stays on `main`: any change that will become a PR gets its own worktree before the first file edit ([docs/agents/issue-sessions.md](docs/agents/issue-sessions.md)).
- One session works on one issue. When a request falls outside it, offer to open a new issue instead of doing it here ([docs/agents/issue-sessions.md](docs/agents/issue-sessions.md)).

## Topics

| File | What it covers |
|------|----------------|
| [docs/agents/git.md](docs/agents/git.md) | Commit messages, explicit git commands, branches, pull requests |
| [docs/agents/security.md](docs/agents/security.md) | Name the security consequences of any change to a service or the cluster |
| [docs/agents/answering-questions.md](docs/agents/answering-questions.md) | "How can I …" means teach the commands, don't run them; "what about …" gets an answer before any commit |
| [docs/agents/vague-requests.md](docs/agents/vague-requests.md) | For a vague wish, state the plan (names, flags, files) and wait before changing anything |
| [docs/agents/environment.md](docs/agents/environment.md) | No `sudo`, rootless containers |
| [docs/agents/issue-sessions.md](docs/agents/issue-sessions.md) | One session per issue, in its own worktree; offer a new issue when the user diverges |
| [docs/agents/orchestrating.md](docs/agents/orchestrating.md) | Orchestrated runs: one subagent per issue, auto-merge when all checks pass |
| [docs/agents/adding-roles.md](docs/agents/adding-roles.md) | "Add a role for X": open the issue, write only the role, pin the latest exact release, auto-merge when all checks pass |
| [docs/agents/ad-hoc-fixes.md](docs/agents/ad-hoc-fixes.md) | A standalone fix outside the session's issue: one subagent, its own issue and PR, auto-merge when all checks pass |

## Per-directory instructions

| File | What it covers |
|------|----------------|
| [01-opentofu/AGENTS.md](01-opentofu/AGENTS.md) | OpenTofu/Proxmox: apply confirmation, state files, SSH agent, verification, VM/LXC ID ranges |
| [02-ansible/CLAUDE.md](02-ansible/CLAUDE.md) | Ansible playbooks |
| [02-ansible-rewrite/CLAUDE.md](02-ansible-rewrite/CLAUDE.md) | The Ansible rewrite: roles, inventory, Molecule, the "add a tool role" recipe |
| [03-argocd-kubernetes/AGENTS.md](03-argocd-kubernetes/AGENTS.md) | Argo CD: sync waves, IP allocations, ExternalSecrets, Reloader opt-ins |
| [.devcontainer/AGENTS.md](.devcontainer/AGENTS.md) | Dev container build verification |
| [docs/journey/AGENTS.md](docs/journey/AGENTS.md) | Write-ups of past work. When the user says "write a report of what we did", read this first and write the report there in its format |
| [docs/plan/AGENTS.md](docs/plan/AGENTS.md) | The roadmap is GitHub issues; design notes live here. Open issues for "Still to do" items; PRs say `Closes #N` |

## Adding instructions

- When the user says "make sure …" (e.g. "make sure to not default to X"), treat it as a durable rule: add it to the relevant `AGENTS.md` as well as doing what was asked.
- When the user gives a lasting instruction about how you should work ("next time …", "from now on …", "always …"), write it into a file in [docs/agents/](docs/agents/) and add it to the Topics table. Don't save it in Claude Code's auto-memory: the user can't easily keep track of instructions there.
- Prefer a check that enforces a rule (a pre-commit hook, a CI job, a Claude Code setting) over prose, and keep the prose short once the check exists.
