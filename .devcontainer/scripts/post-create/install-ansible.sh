#!/usr/bin/env bash
# Installs Ansible and ansible-lint as uv tools.
#
# Not the devcontainers-extra ansible feature: it pip-installs pipx into the
# system Python, which Ubuntu 24.04 blocks (PEP 668).
# ansible-core provides the CLIs (ansible-playbook, ansible-galaxy,
# ansible-vault); the `ansible` package adds the community collections.
# Python is pinned: uv otherwise picks the newest (3.15), which ansible-core
# 2.22 doesn't support (AttributeError on dataclasses._is_type at startup).
# --force replaces a broken install instead of skipping it.
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "$(dirname "$0")/../lib/common.sh"

bash "$(dirname "$0")/install-uv.sh"

ANSIBLE_PYTHON="${ANSIBLE_PYTHON:-3.13}"
ANSIBLE_VENV="$HOME/.local/share/uv/tools/ansible-core"
# argcomplete gives ansible-* their bash completion (below).
if ! ansible --version &>/dev/null \
  || ! "$ANSIBLE_VENV/bin/python" -c 'import argcomplete' &>/dev/null; then
  uv tool install --force --python "$ANSIBLE_PYTHON" ansible-core --with ansible --with argcomplete
fi
if ! ansible-lint --version &>/dev/null; then
  uv tool install --force --python "$ANSIBLE_PYTHON" ansible-lint
fi

for cmd in ansible ansible-config ansible-console ansible-doc ansible-galaxy \
           ansible-inventory ansible-playbook ansible-pull ansible-vault; do
  completion "$cmd" "$ANSIBLE_VENV/bin/register-python-argcomplete" "$cmd"
done
