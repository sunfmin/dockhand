#!/bin/sh
# Test an unpacked release with no access to the caller's store or tools.
set -eu
bin=$1
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT

run() {
    env -i HOME="$home" PATH="$home" "$bin" "$@"
}

[ "$(run --version)" = "dockhand $2" ] || { echo "unexpected dockhand version" >&2; exit 1; }
run doctor >"$home/missing.json"
jq -e '[.findings[].finding | split(" ")[0]] | sort == ["optokens","rex","tailscale"]' "$home/missing.json" >/dev/null
for tool in tailscale rex optokens lsof upnpc sysctl conntrack; do
    cp "$(dirname "$0")/../tests/fake/local-tools" "$home/$tool"
    chmod +x "$home/$tool"
done
run doctor >"$home/ready.json"
jq -e '. == {"findings":[]}' "$home/ready.json" >/dev/null
[ ! -e "$home/.local" ]
# A detached job exercises /bin/sh, the async process runtime and SQLite.
ln -s "$(command -v getconf)" "$home/getconf"
plan=$(run preflight release | jq -er '.plan_id | select(type == "string" and length > 0)')
run preflight release --confirm "$plan" --wait --timeout 10 >"$home/result.json"
jq -e '. == {"findings":[]}' "$home/result.json" >/dev/null
