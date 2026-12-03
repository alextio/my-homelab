# Environment

- **No `sudo`.** You have no root access in the dev container. Don't use `sudo` in commands, or suggest commands that need root. Install tools into `~/.local/bin` with a post-create script (see [.devcontainer/AGENTS.md](../../.devcontainer/AGENTS.md)).
- **Containers run rootless.** Assume Docker (or Podman) runs in rootless mode.
