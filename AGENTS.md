# Agent Instructions — homelab

This repo provisions a Proxmox homelab using **OpenTofu** with a GitOps workflow (Argo CD). Rules specific to each part live next to the code; read the relevant file before editing there.

See [ARCHITECTURE.md](ARCHITECTURE.md) for the repository layout.

## Per-directory instructions

- [01-opentofu/AGENTS.md](01-opentofu/AGENTS.md) — OpenTofu/Proxmox: apply confirmation, state files, SSH agent, verification, VM/LXC ID ranges.
- [02-ansible/CLAUDE.md](02-ansible/CLAUDE.md) — Ansible playbooks (separate repo/submodule).
- [03-argocd-kubernetes/AGENTS.md](03-argocd-kubernetes/AGENTS.md) — Argo CD: sync waves, IP allocations, ExternalSecrets, Reloader opt-ins.
- [.devcontainer/AGENTS.md](.devcontainer/AGENTS.md) — dev container build verification.
- [docs/journey/AGENTS.md](docs/journey/AGENTS.md) — write-ups of past work. When the user says "write a report of what we did", read this first and write the report there in its format.
- [docs/plan/AGENTS.md](docs/plan/AGENTS.md) — the roadmap of future improvements. When a journey report has "Still to do" items, add them to the roadmap; when a roadmap item is done, remove it.

## Never commit secrets
`.env` files, API tokens, SSH private keys, and files with real credentials must never be staged or committed. Check `git diff --cached` before any commit.

## Standing instructions from the user

When the user says "make sure ..." (e.g. "make sure to not default to X"), treat it as a durable rule: add it as an instruction to the relevant `AGENTS.md` in addition to doing what was asked.

When the user gives a lasting instruction about how you should work ("next time …", "from now on …", "always …"), write it into a file in [docs/agents/](docs/agents/) and list that file below. Don't save it in Claude Code's auto-memory: the user can't easily keep track of instructions there.

- [docs/agents/answering-questions.md](docs/agents/answering-questions.md): "how can I …" means teach the commands, don't run them.

## Surface security risks

Whenever the user is considering a change to a service or the cluster (a proposal, a question like "how can I…", or a request to do it), name its security consequences before or alongside the how, not after it's done. The user may not see them otherwise. In particular, call out:

- **Removed or weakened authentication**: what becomes reachable without a login, and from where (the LAN, any pod in the cluster, a Coder workspace).
- **Bypass paths**: a service protected only at the ingress (Traefik, oauth2-proxy) is still open to anything that can reach its Service directly.
- **Who gets what access**: e.g. oauth2-proxy lets every Dex user through, so adding a Dex user grants access to every service behind it.
- **Where secrets and keys live**: new copies of a credential or private key (Bitwarden, Git, another cluster), and who can read them.
- **Blast radius**: what an attacker could do with the thing being exposed (a CA key can mint trusted certs for every device; an admin UI can change DNS for the whole network).

Say how big the risk is and what would mitigate it. Keep it short, and don't block on it: the user decides.

## Git: commits, branches and pull requests

See [docs/agents/git.md](docs/agents/git.md).
