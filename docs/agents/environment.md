# Environment

- **User tools go in `~/.local/bin`**, in the dev container with a post-create script (see [.devcontainer/AGENTS.md](../../.devcontainer/AGENTS.md)): the container is rebuilt, and a system-wide install made by hand is lost.
- **Containers run rootless.** Assume Docker (or Podman) runs in rootless mode.
