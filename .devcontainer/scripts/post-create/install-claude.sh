#!/usr/bin/env bash
# Installs Claude Code with Anthropic's installer.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

if ! claude --version &>/dev/null; then
  curl -fsSL https://claude.ai/install.sh | bash
fi
