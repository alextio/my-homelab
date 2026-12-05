#!/usr/bin/env bash
# Usage: scripts/bump-release.sh <role> [<version>] [<prefix>]
#   scripts/bump-release.sh helm 3.22.1
#   scripts/bump-release.sh podman_docker 5.8.1 podman_docker_compose
#
# Sets <prefix>_version in roles/<role>/defaults/main.yml (when a version is
# given), then fills in every entry of <prefix>_sha256: for each platform key
# it works out the download URL with the role's own vars/main.yml
# (<prefix>_url, with <prefix>_target set to the key), downloads the file and
# records its sha256. <prefix> defaults to the role name.
#
# CI runs this on Renovate's PRs, which change only the version.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD

die() { echo "bump-release: $*" >&2; exit 1; }

[[ $# -ge 1 && $# -le 3 ]] || die "usage: $0 <role> [<version>] [<prefix>]"
role=$1 version=${2:-} prefix=${3:-$1}
defaults=roles/$role/defaults/main.yml
vars=roles/$role/vars/main.yml
[[ -f $defaults && -f $vars ]] || die "no $defaults or $vars"
grep -q "^${prefix}_sha256:" "$defaults" || die "$defaults has no ${prefix}_sha256"

if [[ -n $version ]]; then
  version=${version#v}
  grep -q "^${prefix}_version:" "$defaults" || die "$defaults has no ${prefix}_version"
  sed -i.bak -E "s/^(${prefix}_version: ).*/\1\"${version}\"/" "$defaults" && rm -f "$defaults.bak"
fi

# render <target> <expression>: the expression with the role's variables.
# Runs in an empty folder, so no ansible.cfg (inventory, vault) is read.
render() {
  local out
  out=$(cd "$work" && ANSIBLE_LOAD_CALLBACK_PLUGINS=1 \
    ANSIBLE_STDOUT_CALLBACK=ansible.builtin.minimal \
    ansible localhost -c local -i localhost, \
    -m ansible.builtin.debug -a "msg={{ $2 }}" \
    -e @"$root/$defaults" -e @"$root/$vars" -e "${prefix}_target=$1" 2>&1) \
    || die "can't render $2: $out"
  python3 -c 'import json, sys; print(json.loads(sys.argv[1].split("=> ", 1)[1])["msg"])' "$out"
}

work=$(mktemp -d)
tmp=$work/download
trap 'rm -rf "$work"' EXIT
keys=$(render none "${prefix}_sha256.keys() | join(' ')")
for key in $keys; do
  url=$(render "$key" "${prefix}_url")
  echo "$key: $url" >&2
  curl -fsSL --retry 3 -o "$tmp" "$url" || die "download failed: $url"
  sum=$(sha256sum "$tmp" | cut -d' ' -f1)
  python3 - "$defaults" "${prefix}_sha256" "$key" "$sum" <<'PY'
import re, sys
path, block, key, value = sys.argv[1:]
lines = open(path).read().split("\n")
inside = False
for i, line in enumerate(lines):
    if line.startswith(block + ":"):
        inside = True
        continue
    if inside:
        if not line.startswith(" "):
            break
        m = re.match(r"^(\s+)" + re.escape(key) + r":", line)
        if m:
            lines[i] = f'{m.group(1)}{key}: "{value}"'
            break
else:
    sys.exit(f"{key} not found in {block}")
open(path, "w").write("\n".join(lines))
PY
done
