#!/usr/bin/env bash
# Run playbooks/<name>/sync.yml for each named playbook, in the order given.
# Usage: ./run.sh <name>... [-H|--host <hosts>] [ansible-playbook args]
#   ./run.sh dns bash git
#   ./run.sh dns --limit pi --check --diff
#   ./run.sh t3code -H coder-1
# Leading arguments that don't start with "-" are playbook names; the first
# argument starting with "-" and everything after it is forwarded to
# ansible-playbook. -H/--host <hosts> (anywhere on the line) is shorthand for
# -e target_hosts=<hosts>, the variable each sync.yml's `hosts:` reads; it
# takes an inventory host, group or pattern (e.g. coder-1, REMOTE_SERVERS).
# Continues on failure; exits non-zero if any failed.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Pull out -H/--host first, so it works before or after the playbook names.
# (Ansible's own -t is --tags, hence -H.)
args=()
host_args=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -H|--host)
            if [[ $# -lt 2 || -z "$2" ]]; then
                echo "$1 needs a host or group" >&2
                exit 2
            fi
            host_args=(-e "target_hosts=$2")
            shift 2
            ;;
        --host=*)
            host_args=(-e "target_hosts=${1#--host=}")
            shift
            ;;
        *)
            args+=("$1")
            shift
            ;;
    esac
done
set -- ${args[@]+"${args[@]}"}

names=()
while [[ $# -gt 0 && "$1" != -* ]]; do
    names+=("$1")
    shift
done

usage() {
    echo "Usage: $0 <name>... [-H|--host <hosts>] [ansible-playbook args]" >&2
    echo "Available playbooks:" >&2
    for dir in "$SCRIPT_DIR"/playbooks/*/; do
        [[ -f "$dir/sync.yml" ]] && echo "    $(basename "$dir")" >&2
    done
}

if [[ ${#names[@]} -eq 0 ]]; then
    usage
    exit 2
fi

# Validate every name up front so a typo doesn't fail halfway through.
for name in "${names[@]}"; do
    if [[ ! -f "$SCRIPT_DIR/playbooks/$name/sync.yml" ]]; then
        echo "Unknown playbook: $name" >&2
        usage
        exit 2
    fi
done

# Use this repo's ansible.cfg (roles_path, inventory, vault password file)
# from any directory; Ansible only looks for it in the current one.
export ANSIBLE_CONFIG="${ANSIBLE_CONFIG:-$SCRIPT_DIR/ansible.cfg}"

failed=()
for name in "${names[@]}"; do
    playbook="$SCRIPT_DIR/playbooks/$name/sync.yml"
    echo "==> Running $playbook"
    if ! ansible-playbook "$playbook" "$@" ${host_args[@]+"${host_args[@]}"}; then
        failed+=("$name")
    fi
done

if [[ ${#failed[@]} -gt 0 ]]; then
    echo ""
    echo "==> FAILED playbooks:"
    for f in "${failed[@]}"; do
        echo "    $f"
    done
    exit 1
fi
