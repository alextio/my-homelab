# Architecture

A Proxmox homelab built in three layers, each in its own numbered directory and applied in order:

```
 Proxmox host
     │  01-opentofu     tofu: cloud-init template, cloned VMs, LXCs
     ▼
 Ubuntu 24.04 VMs
     │  02-ansible      playbooks: host config, k3s + Argo CD bootstrap
     ▼
 k3s cluster ── Argo CD ◄── git (main) ── 03-argocd-kubernetes
                   │                       (watches manifests/, syncs apps/)
                   ▼
              services (MetalLB, Traefik, cert-manager, AdGuard, ...)
```

Each layer only provisions what the next one needs. OpenTofu stops at "VM with SSH access", Ansible stops at "k3s with Argo CD installed", and everything after that is reconciled by Argo CD from Git.

## Layout

| Path | Role | Notes |
|------|------|-------|
| [01-opentofu/proxmox/](01-opentofu/proxmox/) | Downloads the Ubuntu 24.04 cloud image, builds a template VM (ID 9000), clones VMs and creates LXCs | Local state. See its [README](01-opentofu/proxmox/README.md) |
| [02-ansible/](02-ansible/) | One role per tool, playbooks per host group (`playbooks/<group>.yml`); `k3s_cluster.yml` bootstraps k3s and installs Argo CD | See its [README](02-ansible/README.md) |
| [03-argocd-kubernetes/](03-argocd-kubernetes/) | GitOps repo: `app-of-apps.yaml` plus `manifests/` and `apps/` | See its [README](03-argocd-kubernetes/README.md) |
| [mise.toml](mise.toml) | Tasks with tab completion of their arguments, named `<area>:<task>` (`mise ansible:run dev_servers coder-1`); `mise tasks` lists them | Conventions for new tasks are at its top |
| [scripts/](scripts/) | One-off helpers: Proxmox user permissions, k3sup/flux bootstrap, Colima k3s node | Not part of the main flow |
| [.devcontainer/](.devcontainer/) | Dev container with the tooling (`tofu`, `kubectl`, ...) | |
| [docs/](docs/) | Conventions, e.g. [agent instructions](docs/agents/), such as [git](docs/agents/git.md),, and [journey/](docs/journey/) write-ups of each service as it was set up, and [plan/](docs/plan/) design notes for roadmap items (the roadmap itself is GitHub issues) | |

### 01-opentofu

- Uses the `bpg/proxmox` provider. It needs both an API token and an SSH agent, because file uploads go over SSH.
- Cloud-init (`proxmox/cloud-init/`) only does OS bootstrap: users, packages, SSH hardening.
- `terraform.tfvars` holds the VM and LXC definitions. VM IDs must be 1000 or higher and LXC IDs 100–999.
- State is local (`terraform.tfstate`) with no remote backend.

### 02-ansible

- Hosts are picked with `--limit` and roles with `--tags`, through the `justfile` (`just run <playbook> <host> <tags>`) or the root `mise.toml` (`mise ansible:run <playbook> <host> <tags>`, which tab-completes playbooks, hosts and tags). The inventory is `inventory/hosts.yml` plus `inventory/proxmox.yml`, generated from OpenTofu. Secrets are in Ansible Vault under `inventory/group_vars/**/vault.yml`.
- `playbooks/k3s_cluster.yml` installs k3s (Traefik and servicelb disabled, since Argo CD manages them) with the `k3s.orchestration` collection, then Argo CD via Helm (`argocd_bootstrap`), and creates the Bitwarden token Secret that External Secrets needs.
- Each role has a Molecule scenario that CI runs.

### 03-argocd-kubernetes

- `app-of-apps.yaml` is the root `Application`. It points at `manifests/`, which has one `Application` per service.
- Each `Application` consumes its config from `apps/<service>/` (Helm values, custom resources).
- Ordering is controlled by sync waves: CRDs, then operators, then ingress, then workloads. The table is in [03-argocd-kubernetes/AGENTS.md](03-argocd-kubernetes/AGENTS.md).
- **Argo CD deploys whatever is on `main`.** That is why nothing is pushed to `main` directly.

## Cross-cutting concerns

**Secrets** live in three places, depending on the layer:

| Layer | Mechanism |
|-------|-----------|
| OpenTofu | `terraform.tfvars` and `.env`, gitignored |
| Ansible | Ansible Vault (`vault.yml`), password in gitignored `.vault_pass` |
| Cluster | Bitwarden Secrets Manager, pulled by External Secrets through the `bitwarden` `ClusterSecretStore`. No `kind: Secret` is committed |

**Networking.** MetalLB hands out LAN addresses from a fixed pool. Traefik is the single HTTP/HTTPS ingress, and AdGuard Home serves DNS for `*.lan`. The authoritative list of pinned IPs is the table in [03-argocd-kubernetes/AGENTS.md](03-argocd-kubernetes/AGENTS.md), so it isn't repeated here.

**One repo.** `02-ansible` and `03-argocd-kubernetes` used to be submodules (`alextio/my-ansible-playbooks` and `alextio/my-homelab-k8s`, now archived with their history). They're plain directories now. Argo CD reads `03-argocd-kubernetes/` from this repo, so every Argo CD source path starts with `03-argocd-kubernetes/`.

## Instructions for agents

Rules for working in each area live next to the code: [AGENTS.md](AGENTS.md) (root), [01-opentofu/AGENTS.md](01-opentofu/AGENTS.md), [03-argocd-kubernetes/AGENTS.md](03-argocd-kubernetes/AGENTS.md) and [.devcontainer/AGENTS.md](.devcontainer/AGENTS.md).
