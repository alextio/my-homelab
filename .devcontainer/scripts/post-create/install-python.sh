#!/usr/bin/env bash
# Installs python3 (uv-managed, user-space; the image has none). --default
# also links python, python3 and python3.X into ~/.local/bin. Idempotent: a
# no-op when present.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

bash "$(dirname "$0")/install-uv.sh"

PYTHON_VERSION="${PYTHON_VERSION:-3.13}"
uv python install "$PYTHON_VERSION" --default --preview-features python-install-default
