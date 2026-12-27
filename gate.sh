#!/bin/sh
# The definition of "may land": the same wherever it runs
# (`tide-cli help gate`).
set -eu
cd "$(dirname "$0")"
start=$(date +%s)
# The toolchain MoonBit's default channel offers now, whatever the PATH of
# the shell that started it: scripts/moon-path finds or installs it, and
# fails unless it prints exactly the pair the channel names. Every step
# below runs on that one pair, which the gate names first.
. scripts/moon-path
echo "gate: $TIDE_CLI_MOON, moonc $TIDE_CLI_MOONC" >&2

moon fmt --check
# A warning is an error: a table's missing variant fails here.
moon check --deny-warn --target native
# Each C stub as Windows' build of the release reads it, which no host
# here builds before a cut: a POSIX-only header or call outside an
# `#ifndef _WIN32` block fails here, named by file and line
# (scripts/posix-only.sh).
scripts/posix-only.sh
# The pure packages' contracts, alone, before the tests.
moon prove
# Every scratch directory a test makes is gone after: one the tests leave
# (its maker ended) fails here, named (scripts/scratch-left.sh). They make
# them in a directory of this gate's own, so what a run beside it leaves,
# killed, is not counted.
# Those an earlier run left, ended by a signal (its limit) before its tests'
# defers ran, are removed first, and this run's as it ends, however it ends.
scripts/scratch-left.sh sweep
TIDE_CLI_SCRATCH=$(scripts/scratch-left.sh run)
export TIDE_CLI_SCRATCH
# Every process this run starts, each inheriting that directory, is ended
# before it returns, however it ends: a test's helper that leaves the
# gate's session (setsid), or a build tool with its compilers in groups
# of their own, could keep writing into the checkout after the gate
# returns (scripts/procs-left.sh). By the trap, and by a watcher in a
# session of its own, which a gate ended by a signal leaves running 5 s: a
# SIGKILL runs no trap, and a limit's misses what starts meanwhile.
watcher=$(scripts/procs-left.sh watch "$TIDE_CLI_SCRATCH" $$)
trap 'ended=$?; [ "$ended" -ge 128 ] || kill "$watcher" 2>/dev/null; scripts/procs-left.sh end "$TIDE_CLI_SCRATCH" $$ "$watcher"; scripts/scratch-left.sh sweep "$TIDE_CLI_SCRATCH"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
# The tests, the real binary's among them, run by slimfit in place of
# `moon test`, held to its baseline.
slimfit check
scripts/scratch-left.sh check

require_version() {
    said=$("$1" --version 2>&1) || said="no $1: $said"
    has=$(printf '%s\n' "$said" | sed -nE "s/^$1 ([0-9]+\.[0-9]+\.[0-9]+).*/\1/p")
    if [ "$(printf '%s\n' "$2" "$has" | sort -t. -k1,1n -k2,2n -k3,3n | sed -n 1p)" != "$2" ]; then
        echo "gate: $1 check needs $1 $2 or newer, got '$said'. Run brew upgrade sunfmin/tap/$1 (or brew install sunfmin/tap/$1)." >&2
        exit 1
    fi
}
# Check the tagged build and formula, then renew the development stamp
# so the next build reuses it.
require_version sendoff 0.1.0
sendoff check
packaging/release.sh dry
moon build --target native --release
# The documents, each under its kind and within its budget.
docfit check
# Each stand-in answers its cases and each promise has its test.
require_version truefit 0.1.44
truefit check
# Check each declared model and the traces that back it.
if grep -q '^[[:space:]]*\[\[[[:space:]]*model[[:space:]]*\]\]' truefit.toml; then
    truefit model >/dev/null
fi
echo "gate: green in $(( $(date +%s) - start ))s" >&2
