# Agent Instructions — homelab

This repo provisions a Proxmox homelab using **OpenTofu** with a GitOps workflow (Argo CD). See [ARCHITECTURE.md](ARCHITECTURE.md) for the repository layout.

This file is a table of contents. Read the file for a topic before working on it.

**General rules come from [alextio/my-agent-rules](https://github.com/alextio/my-agent-rules)**: answering, safety, git, issues, PRs and sessions. They are installed globally on each machine, in `~/.claude/rules/shared.md` and `~/.claude/skills/`, so they aren't repeated here. If they aren't loaded in your session, say so before you change anything.

## Hard rules

- Never run anything against live infrastructure (`tofu apply`, playbooks without `--check`) without explicit confirmation in this session.
- The user merges PRs that touch `03-argocd-kubernetes/` (merging deploys) unless their `impact` check passed, and PRs that change that check. You may merge your other PRs here once all checks pass ([docs/agents/git.md](docs/agents/git.md)).

## Topics

| File | What it covers |
|------|----------------|
| [docs/agents/git.md](docs/agents/git.md) | Worktrees and their hooks, what is checked when, who merges what |
| [docs/agents/security.md](docs/agents/security.md) | Examples of the security risks to name here |
| [docs/agents/environment.md](docs/agents/environment.md) | Rootless containers; user tools in `~/.local/bin` |

## Per-directory instructions

| File | What it covers |
|------|----------------|
| [01-opentofu/AGENTS.md](01-opentofu/AGENTS.md) | OpenTofu/Proxmox: apply confirmation, state files, SSH agent, verification, VM/LXC ID ranges |
| [02-ansible/CLAUDE.md](02-ansible/CLAUDE.md) | Ansible: roles, inventory, Molecule, the "add a tool role" recipe |
| [03-argocd-kubernetes/AGENTS.md](03-argocd-kubernetes/AGENTS.md) | Argo CD: sync waves, IP allocations, ExternalSecrets, Reloader opt-ins |
| [.devcontainer/AGENTS.md](.devcontainer/AGENTS.md) | Dev container build verification |
| [docs/journey/AGENTS.md](docs/journey/AGENTS.md) | Write-ups of past work. When the user says "write a report of what we did", read this first and write the report there in its format |
| [docs/plan/AGENTS.md](docs/plan/AGENTS.md) | The roadmap is GitHub issues; design notes live here |

## Adding instructions

- A rule that is only true of this repo goes in the relevant `AGENTS.md`, or in a file in [docs/agents/](docs/agents/) that the Topics table lists. A general one goes in my-agent-rules (`add-agent-rule` skill). Neither goes in Claude Code's auto-memory: the user can't easily keep track of instructions there.
- Prefer a check that enforces a rule (a pre-commit hook, a CI job, a Claude Code setting) over prose, and keep the prose short once the check exists.
