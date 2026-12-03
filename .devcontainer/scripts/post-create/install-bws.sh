#!/usr/bin/env bash
# Installs the bws client. It forwards to the bws-broker container, which holds
# BWS_ACCESS_TOKEN; the real bws CLI and the token never enter this container.
# Always reinstalled so it replaces a real bws left in the home volume.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

install -m 755 "$(dirname "$0")/../../bws-broker/bws" "$BIN/bws"
