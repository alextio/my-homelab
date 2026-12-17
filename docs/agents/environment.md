# Environment

- **Passwordless `sudo`.** coder-1 (the Proxmox VM the agents run on) and the dev container both give the user passwordless `sudo`. Still install user tools into `~/.local/bin`, in the dev container with a post-create script (see [.devcontainer/AGENTS.md](../../.devcontainer/AGENTS.md)): the container is rebuilt, and a system-wide install made by hand is lost.
- **Containers run rootless.** Assume Docker (or Podman) runs in rootless mode.
