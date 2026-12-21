#!/bin/sh
# Test an unpacked release with no access to the caller's store or tools.
# Each failing check names itself and shows what dockhand answered.
set -eu
bin=$1
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT

run() {
    env -i HOME="$home" PATH="$home" "$bin" "$@"
}

fail() {
    echo "smoke: $1" >&2
    [ -z "${2:-}" ] || cat "$2" >&2
    exit 1
}

# expect <file> <jq test> <what failed>
expect() {
    jq -e "$2" "$1" >/dev/null || fail "$3" "$1"
}

# answer <file> <what> <dockhand args>...: run dockhand into <file>.
answer() {
    file=$1 what=$2
    shift 2
    run "$@" >"$file" || fail "$what exited $?" "$file"
}

[ "$(run --version)" = "dockhand $2" ] || fail "unexpected dockhand version"
answer "$home/missing.json" "doctor without tools" doctor
expect "$home/missing.json" '[.findings[].finding | split(" ")[0]] | sort == ["optokens","rex","tailscale"]' \
    "doctor without tools did not report tailscale, rex and optokens missing"
for tool in tailscale rex optokens lsof upnpc sysctl conntrack; do
    cp "$(dirname "$0")/../tests/fake/local-tools" "$home/$tool"
    chmod +x "$home/$tool"
done
answer "$home/ready.json" "doctor with tools" doctor
expect "$home/ready.json" '. == {"findings":[]}' "doctor with tools reported findings"
[ ! -e "$home/.local" ] || fail "doctor wrote under HOME/.local"
# A detached job exercises /bin/sh, the async process runtime and SQLite.
# The job runner is spawned through perl (setsid), and preflight runs getconf.
for tool in getconf perl; do
    path=$(command -v "$tool") || fail "$tool is not on this machine's PATH"
    ln -s "$path" "$home/$tool"
done
answer "$home/plan.json" "preflight release" preflight release
plan=$(jq -er '.plan_id | select(type == "string" and length > 0)' "$home/plan.json") ||
    fail "preflight release answered no plan_id" "$home/plan.json"
answer "$home/result.json" "preflight release --confirm" preflight release --confirm "$plan" --wait --timeout 10
expect "$home/result.json" '. == {"findings":[]}' "the confirmed preflight job reported findings"
