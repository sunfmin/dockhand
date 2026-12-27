#!/bin/sh
# One version of the tool this repository builds. macOS arm64 (tide-cli's
# ADR 0006): this repo builds and tests it; sunfmin/homebrew-tap's release workflow,
# run with `archs=arm64`, signs, notarizes and publishes it. For Linux,
# the cut's tag runs .github/workflows/release.yml. Each architecture
# builds on its own runner with `release.sh binary`. The publish job
# uploads both archives and SHA256SUMS to this repo's GitHub release.
# factorium.toml's `[cut]` runs `packaging/release.sh cut $FACTORIUM_VERSION`,
# the host's work, in a worktree at the base's tip, then `release.sh wait
# $FACTORIUM_VERSION` there, off factorium's heavy queue; then factorium tags
# what they left at HEAD (the tag the wait pushed, there already) and `brew
# upgrade`s the formula.
#
#   release.sh build <vX.Y.Z[-pre]> <outdir>
#                             use the gate's MoonBit toolchain to build
#                             cmd/main for native with the tag's version
#                             stamped (RELEASE_VERSION, read by
#                             scripts/version.sh; moon.mod is not edited),
#                             check it is arm64 and `<name> --version` says
#                             it: <outdir> holds `<name>` and the formula
#                             `<name>.rb`, its url and sha256 left as @URL@
#                             and @SHA256@ for the tap to fill in. Signs
#                             nothing, needs no secret. Refuses first, before
#                             building, a moon.mod `description` the formula
#                             cannot carry (described, below)
#   release.sh binary <vX.Y.Z[-pre]> <outdir>
#                             build's binary alone, on any host moon runs on
#                             (macOS arm64, Linux, Windows in Git Bash):
#                             <outdir> holds `<name>` (`<name>.exe` on
#                             Windows), checked to say `<name> X.Y.Z`; no
#                             arch check, no formula. What
#                             .github/workflows/release.yml runs on each
#                             runner
#   release.sh cut <vX.Y.Z>   test the promoted commit and build it at its
#                             version; changes nothing outside this host
#   release.sh wait <vX.Y.Z>  push the tag of the commit cut passed, run the
#                             tap's release.yml on it and wait for that run,
#                             bounded (RELEASE_WAIT_LIMIT seconds from its own
#                             start, default 2400); a failing `gh run list` /
#                             `gh run view` is asked again until then, and a
#                             run GitHub never gave a runner is dispatched
#                             again. Prints a red run's annotations. One that
#                             fails cancels the run it last dispatched, then
#                             deletes the GitHub release the tag it pushed made
#                             and takes away that tag; a green one leaves the
#                             tag, the one push that runs release.yml. One
#                             ended by TERM leaves the tag and its run both, or
#                             neither (stopped, below)
#   release.sh verify <vX.Y.Z>  verify the Linux tag push and checkout
#   release.sh publish <vX.Y.Z> <dir>
#                             <dir>'s archives and their SHA256SUMS, written
#                             there after checking both build job digests,
#                             as this repo's GitHub release <tag>:
#                             uploaded to it when it is there, a draft among
#                             it (a cut that failed after a publish took its
#                             tag away, and GitHub made the release a draft),
#                             made when it is not; then published, never
#                             left a draft, which no other repo's token sees.
#                             Neither step makes a tag origin lacks
#                             (--verify-tag). What release.yml's publish job
#                             runs
#   release.sh moon           resolve and print the gate's toolchain
#   release.sh dry [<outdir>] what the gate runs: build at the development form
#                             X.Y.Z+<commits>.g<commit>[.dirty] (X.Y.Z+0.dirty
#                             before the first commit) into <outdir>
#                             (a temporary directory, removed after, when none
#                             is given),
#                             check the formula, publish nothing
set -eu
cd "$(dirname "$0")/.."

NAME=$(sed -n 's/^name = "\(.*\)"$/\1/p' moon.mod)
NAME=${NAME##*/}
# The formula's class: the name in CamelCase, as Homebrew names it.
CLASS=$(printf '%s\n' "$NAME" | awk -F- '{ for (i = 1; i <= NF; i++) printf "%s%s", toupper(substr($i, 1, 1)), substr($i, 2) }')
SLUG=sunfmin/dockhand
URL=https://github.com/$SLUG
TAP=sunfmin/homebrew-tap
export GH_HOST=github.com
# The binary's version, written by cmd/main's pre-build. moon runs it again
# only when the stamp is missing (its input is moon.mod), so build removes a
# stamp that is not the one this build wants, and a release's build removes
# its own after: a development build on an unchanged tree reuses the last
# one.
STAMP=cmd/main/version.mbt

usage() {
    echo "usage: release.sh build <vX.Y.Z[-pre]> <outdir> | binary <vX.Y.Z[-pre]> <outdir> | cut <vX.Y.Z> | wait <vX.Y.Z> | verify <vX.Y.Z> | publish <vX.Y.Z> <dir> | moon | dry [<outdir>]" >&2
    exit 2
}

# check_tag <tag> [pre]: a version tag vX.Y.Z (with pre, vX.Y.Z-<pre> too),
# or usage.
check_tag() {
    case "$1" in *[!0-9a-zA-Z.-]*) usage ;; esac
    pattern='^v[0-9]+\.[0-9]+\.[0-9]+$'
    [ -z "${2:-}" ] || pattern='^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'
    printf '%s\n' "$1" | grep -Eq "$pattern" || usage
}

refuse() {
    echo "release: $1" >&2
    exit 1
}

# Check the expanded URLs, including pushurl and any Git URL rewrites.
check_origin() {
    case "$1" in "$URL"|"$URL.git") ;; *) refuse "unexpected Dockhand origin" ;; esac
}

live_ref() {
    [ "$(git ls-remote --refs origin "$1")" = "$(printf '%s\t%s' "$head" "$1")" ]
}

# promoted: the checkout is clean, at $head, and origin's master holds $head,
# as its tip or an ancestor of it: master may move on while a release waits for
# its runner. The tip is fetched, since it may be newer than this checkout, into
# FETCH_HEAD alone (--refmap=): the cut's worktree shares its refs with others.
promoted() {
    [ "$NAME" = dockhand ] || refuse "wrong package"
    check_origin "$(git remote get-url --all origin)"
    changes=$(git status --porcelain)
    [ -z "$changes" ] || refuse "dirty Dockhand checkout"
    [ "$(git rev-parse HEAD)" = "$head" ] || refuse "checkout changed during build"
    git fetch --quiet --no-tags --refmap= origin refs/heads/master ||
        refuse "cannot read Dockhand master"
    git merge-base --is-ancestor "$head" FETCH_HEAD ||
        refuse "$head is not on Dockhand master"
}

# The tap runs on its own main and checks out Dockhand in a second tree.
# Linux runs on the pushed tag itself. Both consume a lightweight tag.
workflow() {
    [ "${GITHUB_REPOSITORY:-}" = "$1" ] && [ "${GITHUB_EVENT_NAME:-}" = "$2" ] &&
        [ "${GITHUB_RUN_ATTEMPT:-}" = 1 ] && [ "${GITHUB_REF:-}" = "$3" ] &&
        [ "${GITHUB_WORKFLOW_REF:-}" = "$1/.github/workflows/release.yml@$3" ] &&
        [ "${GITHUB_WORKFLOW_SHA:-}" = "$4" ] && [ "${GITHUB_SHA:-}" = "$4" ] ||
        refuse "unexpected release workflow or revision"
}

consumer() {
    promoted
    ref=refs/tags/$1
    [ "$(git rev-parse "$ref")" = "$head" ] || refuse "wrong local tag"
    live_ref "$ref" || refuse "$ref does not point to the promoted commit"
    if [ "$2" = tap ]; then
        [ "${REPO:-}" = "$NAME" ] && [ "${TAG:-}" = "$1" ] && [ "${ARCHS:-}" = arm64 ] ||
            refuse "unexpected tap inputs"
        tap_head=$(git -C "$GITHUB_WORKSPACE/tap" rev-parse HEAD)
        workflow "$TAP" workflow_dispatch refs/heads/main "$tap_head"
    else
        workflow "$SLUG" push "$ref" "$head"
    fi
}

# binary <release or empty> <outdir>: the binary in <outdir>, `<name>`, or
# `<name>.exe` on Windows; answers (in $version) the version it says, and (in
# $bin) its path. An empty release builds the development form.
binary() {
    if [ -n "$1" ]; then export RELEASE_VERSION="$1"; else unset RELEASE_VERSION; fi
    rm -rf "$2"
    mkdir -p "$2"
    sh scripts/version.sh moon.mod "$2/version.mbt"
    cmp -s "$2/version.mbt" "$STAMP" || rm -f "$STAMP"
    rm -f "$2/version.mbt"
    built=$(moon build --target native --release cmd/main) || {
        rm -f "$STAMP"
        exit 1
    }
    [ -z "$1" ] || rm -f "$STAMP"
    # On Windows moon names it `D:\...\main.exe`, its lines ending CRLF.
    exe=$(printf '%s\n' "$built" | tr -d '\r' | sed -En 's/^.* native +((\/|[A-Za-z]:).*main\.exe)$/\1/p')
    [ -f "$exe" ] || {
        echo "release: moon build named no main.exe: $built" >&2
        exit 1
    }
    bin=$2/$NAME
    case $(uname -s) in MINGW* | MSYS*) bin=$bin.exe ;; esac
    cp "$exe" "$bin"
    # Moon's runtime carries absolute paths to the builder's home in
    # debug symbols. Strip the distribution copy before the tap signs it.
    case $(uname -s) in Darwin|Linux) strip -S "$bin" ;; esac
    digest=$(shasum -a 256 "$bin")
    answer=$("$bin" --version)
    answer=$(printf '%s' "$answer" | tr -d '\r')
    version=${answer#"$NAME "}
    [ "$answer" = "$NAME $version" ] || refuse "wrong binary name"
    [ -z "$1" ] || [ "$version" = "$1" ] || refuse "wrong binary version"
}

# described: answers (in $desc) moon.mod's `description`, the formula's
# desc and its one home, or refuses it, naming the rule it breaks: one
# English sentence of what the tool does for an agent, at most 80 characters
# (Homebrew's MAX_DESC_LENGTH), not starting with the tool's name, naming no
# way it is made (`binary`, `parses a command`), no period at its end.
described() {
    desc=$(sed -n 's/^description = "\(.*\)"$/\1/p' moon.mod)
    lower=$(printf '%s\n' "$desc" | tr '[:upper:]' '[:lower:]')
    if [ -z "$desc" ]; then
        broken="is empty"
    elif [ ${#desc} -gt 80 ]; then
        broken="is ${#desc} characters, more than Homebrew's 80"
    else
        case $lower in
        "$NAME"*) broken="starts with the tool's name" ;;
        *binary* | *"parses a command"*) broken="says how the tool is made ('binary', 'parses a command'), not what it does" ;;
        *.) broken="ends with a period" ;;
        *) return 0 ;;
        esac
    fi
    echo "release: moon.mod's description \"$desc\" $broken: write one English sentence of what $NAME does for an agent, at most 80 characters, not starting with its name, without 'binary' or 'parses a command', with no period at its end" >&2
    exit 1
}

# Keep the formula's selection sentence in sync with the skill's front matter.
for_agents() {
    agent=
    skill="skills/$NAME/SKILL.md"
    [ -f "$skill" ] || return 0
    when=$(awk '
        NR == 1 { if ($0 != "---") exit 1; next }
        /^---$/ { closed = 1; exit }
        /^description:/ { count++; sub(/^description:[[:blank:]]*/, ""); text = $0 }
        END {
            if (!closed || count != 1 || text !~ /^Use when .+/) exit 1
            print text
        }
    ' "$skill") || refuse "$skill needs one front matter description starting with Use when"
    length=$(printf '%s' "$when" | LC_ALL=C.UTF-8 wc -m)
    [ "$length" -le 150 ] || refuse "$skill description must be at most 150 characters"
    agent="  # audience: agent
  # agent-when: $when
"
}

# build <release or empty> <outdir>: the macOS arm64 binary and the formula
# in <outdir>; answers (in $version) the version the binary says. An empty
# release builds the development form. The formula's desc and agent lines are
# checked first, before anything is built.
build() {
    described
    for_agents
    binary "$1" "$2"
    archs=$(lipo -archs "$bin")
    [ "$archs" = arm64 ] || {
        echo "release: $bin holds '$archs', expected arm64" >&2
        exit 1
    }
    cat >"$2/$NAME.rb" <<FORMULA
class $CLASS < Formula
${agent}  desc "$desc"
  homepage "$URL"
  url "@URL@"
  sha256 "@SHA256@"
  version "$version"

  depends_on arch: :arm64
  depends_on :macos

  def install
    bin.install "$NAME"
  end

  test do
    assert_equal "$NAME #{version}", shell_output("#{bin}/$NAME --version").strip
  end
end
FORMULA
    ruby -c "$2/$NAME.rb" >/dev/null
    [ "$(shasum -a 256 "$bin")" = "$digest" ] || refuse "Mac binary changed during checks"
}

# Publish the two Linux archives and their checksums. Name the files
# explicitly so a stray store or credential in the staging area stays out.
publish() {
    (
        cd "$2"
        x86=$NAME-${1#v}-linux-x86_64.tar.gz
        arm=$NAME-${1#v}-linux-arm64.tar.gz
        rm -f SHA256SUMS
        sha256sum -- "$x86" "$arm" >SHA256SUMS
        printf '%s  %s\n' "${X86_SHA256:?}" "$x86" "${ARM_SHA256:?}" "$arm" |
            cmp - SHA256SUMS || refuse "Linux archives differ from tested builds"
        cat SHA256SUMS
        if gh release view "$1" >/dev/null 2>&1; then
            gh release upload "$1" --clobber -- "$x86" "$arm" SHA256SUMS
        else
            gh release create "$1" --verify-tag --title "$NAME ${1#v}" \
                --notes "$NAME ${1#v} for Linux (x86_64, arm64). macOS arm64: \`brew install sunfmin/tap/$NAME\`, signed and notarized." \
                -- "$x86" "$arm" SHA256SUMS
        fi
    )
    # An upload leaves a draft a draft: published here, on its tag.
    gh release edit "$1" --verify-tag --draft=false >/dev/null
}

# finish: what the wait leaves when it ends. A run it dispatched and did not
# see finish is cancelled first, looked for once more when it was not seen
# yet, so it does not go on to fail on a tag taken away; then a tag it
# pushed is taken away, unless it is green (pushed cleared): that tag is
# the version's, which factorium tags on the same commit, and its one push
# runs release.yml. The release that push made is deleted before its tag:
# GitHub turns a release whose tag is gone into a draft, which the tap's
# mirror, seeing no draft, waits on when the next cut pushes the tag again.
pending=
pushed=
finish() {
    let_go
    if [ -n "$pending" ]; then
        # From here a TERM takes the tag away too: this run is given up.
        pending=
        [ -n "$run" ] || run=$(new_run) || run=
        echo "release: cancelling run ${run:-of $NAME $tag: none found in $TAP}" >&2
        [ -z "$run" ] || gh run cancel "$run" -R "$TAP" >&2 || true
    fi
    [ -n "$pushed" ] || return 0
    live_ref "refs/tags/$tag" || refuse "tag moved, leaving remote release untouched"
    if gh release view "$tag" -R "$SLUG" >/dev/null 2>&1; then
        echo "release: deleting $SLUG's release $tag" >&2
        gh release delete "$tag" -R "$SLUG" --yes >&2 ||
            echo "release: $SLUG's release $tag is left: delete it before the next cut" >&2
    fi
    untag
}

# untag: takes away the tag this wait pushed, where it is still on $pushed.
untag() {
    git push --quiet --force-with-lease="refs/tags/$tag:$pushed" origin ":refs/tags/$tag"
}

# stopped: the wait is ended by TERM, with 2 s to exit, so it makes one call at
# most. With a run out it leaves the tag and the run: the version is made
# without it, and factorium waits for it. With none (the last one lost, or
# given up by finish) nothing would publish the tag, so it takes it away, and
# the version is cut again.
stopped() {
    trap '' TERM
    trap - EXIT
    if [ -n "$pending" ]; then
        echo "release: stopped: $tag and its run ${run:-in $TAP} are left to finish" >&2
    elif [ -n "$pushed" ]; then
        echo "release: stopped with no run of $NAME $tag: taking away its tag" >&2
        untag
    fi
    exit 143
}

# hold, let_go: between them a TERM waits, and is acted on at let_go. A command
# there runs `unstopped`, as TERM reaches every process of the wait: one cut
# short would leave unknown whether GitHub has the tag or the run.
held=
hold() {
    trap 'held=yes' TERM
}
let_go() {
    trap stopped TERM
    [ -z "$held" ] || stopped
}
unstopped() {
    (
        trap '' TERM
        exec "$@"
    )
}

# pause <seconds>: a sleep a TERM ends at once, though only this shell gets it.
pause() {
    sleep "$1" >/dev/null 2>&1 &
    wait $! || true
}

# untagged: origin can take $tag on $head, and has it on nothing yet.
untagged() {
    promoted
    check_origin "$(git remote get-url --push --all origin)"
    existing=$(git ls-remote --refs origin "refs/tags/$tag")
    [ -z "$existing" ] || refuse "tag already exists"
}

# latest_run <tag>: the id of the newest run of the tap's release.yml on
# $NAME <tag>, or nothing.
latest_run() {
    gh run list -R "$TAP" --workflow release.yml --branch main --event workflow_dispatch --limit 50 \
        --json databaseId,displayTitle \
        --jq "[.[] | select(.displayTitle == \"$NAME $1\") | .databaseId] | max // empty"
}

# new_run: the id of the run last dispatched on $tag, the newest that is not
# $before, or nothing while there is none.
new_run() {
    newest=$(latest_run "$tag") || return
    [ "$newest" = "$before" ] || echo "$newest"
}

# in_time: the wait's limit is not up.
in_time() {
    [ $(($(date +%s) - started)) -lt "$limit" ]
}

# dispatch: runs the tap's release.yml on $tag and waits for $run, its run.
# The first one pushes the tag, with nothing between the two: factorium's own
# tag step accepts it on that same commit.
dispatch() {
    run=
    hold
    if [ -z "$pushed" ]; then
        unstopped git push --quiet --force-with-lease="refs/tags/$tag:" origin "$head:refs/tags/$tag"
        pushed=$head
    fi
    unstopped gh workflow run release.yml -R "$TAP" --ref main -f repo="$NAME" -f "tag=$tag" -f archs=arm64
    pending=yes
    let_go
    while :; do
        # A failing gh (seen: HTTP 500) is asked again, within the limit.
        run=$(new_run) || run=
        [ -z "$run" ] || break
        in_time || {
            echo "release: no release.yml run of $NAME $tag in $TAP after ${limit}s$lost" >&2
            exit 1
        }
        pause 5
    done
    echo "release: waiting for https://github.com/$TAP/actions/runs/$run"
}

# run_jobs: $run's jobs, a line each: its id, its runner's id (0: GitHub gave
# it none) and how many steps it ran. Nothing when 5 tries cannot read them.
run_jobs() {
    for _ in 1 2 3 4 5; do
        # Printed only once read: a failing `gh api` puts the error's body on
        # stdout.
        read_jobs=$(gh api "repos/$TAP/actions/runs/$run/jobs" \
            --jq '.jobs[] | "\(.id) \(.runner_id // 0) \(.steps | length)"') && {
            echo "$read_jobs"
            return
        }
        pause 5
    done
}

# annotations <jobs>: what GitHub says of each job, a line each: the only
# reason there is for a job that never ran, which has no log.
annotations() {
    echo "$1" | while read -r job _; do
        [ -z "$job" ] || gh api "repos/$TAP/check-runs/$job/annotations" </dev/null \
            --jq '.[] | "release: " + .annotation_level + ": " + .message' || true
    done
}

# never_started <jobs>: there are jobs, and none had a runner or ran a step.
never_started() {
    [ -n "$1" ] && ! echo "$1" | grep -qv ' 0 0$'
}

# The gate exports its verified pair. Publication alone needs no compiler.
case "${1:-}" in
build|binary|cut|moon|dry)
    . scripts/moon-path
    echo "release: $TIDE_CLI_MOON, moonc $TIDE_CLI_MOONC" >&2
    ;;
esac

case "${1:-}" in
build)
    [ $# -eq 3 ] || usage
    check_tag "$2" pre
    if [ -n "${GITHUB_ACTIONS:-}${GITHUB_REPOSITORY:-}" ]; then
        check_tag "$2"
        head=$(git rev-parse HEAD)
        consumer "$2" tap
        build "${2#v}" "$3"
        consumer "$2" tap
    else
        build "${2#v}" "$3"
    fi
    echo "release: built $NAME $version, arm64, in $3"
    exit 0
    ;;
binary)
    [ $# -eq 3 ] || usage
    check_tag "$2" pre
    binary "${2#v}" "$3"
    echo "release: built $bin, $NAME $version"
    exit 0
    ;;
verify)
    [ $# -eq 2 ] || usage
    check_tag "$2"
    head=$(git rev-parse HEAD)
    consumer "$2" linux
    exit 0
    ;;
publish)
    [ $# -eq 3 ] || usage
    check_tag "$2"
    [ "${GH_REPO:-}" = "$SLUG" ] || refuse "wrong publication target"
    head=$(git rev-parse HEAD)
    consumer "$2" linux
    publish "$2" "$3"
    echo "release: published $NAME $2"
    exit 0
    ;;
moon)
    [ $# -eq 1 ] || usage
    exit 0
    ;;
dry)
    [ $# -le 2 ] || usage
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    out=${2:-$tmp/dist}
    build "" "$out"
    # +0.dirty: a repository with no commit yet, as `tide-cli new` leaves it.
    printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+\+([0-9]+\.g[0-9a-f]+(\.dirty)?|0\.dirty)$' || {
        echo "release: $out/$NAME --version says '$version', not X.Y.Z+<commits>.g<commit>[.dirty] or X.Y.Z+0.dirty" >&2
        exit 1
    }
    echo "release: dry ok ($NAME $version, arm64, $out)"
    exit 0
    ;;
cut|wait) [ $# -eq 2 ] || usage ;;
*) usage ;;
esac
check_tag "$2"
tag=$2
head=$(git rev-parse HEAD)
[ "${FACTORIUM_VERSION:-}" = "$tag" ] || refuse "wrong Factorium version"

if [ "$1" = cut ]; then
    # Built here first: a tag goes out only on a commit that builds at its
    # version.
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    promoted
    moon test --target native
    build "${tag#v}" "$tmp/dist"
    echo "release: $NAME $tag builds: release.sh wait $tag publishes it"
    exit 0
fi

started=$(date +%s)
# Room for two runs GitHub gives no runner (it gives up after about 900s) and a
# green one (about 200s); [cut]'s `limit` leaves room after it for finish.
limit=${RELEASE_WAIT_LIMIT:-2400}
# What a wait that fails adds to its reason once a run got no runner.
lost=

trap finish EXIT
trap stopped TERM
untagged
before=$(latest_run "$tag")
dispatch
while :; do
    state=$(gh run view "$run" -R "$TAP" --json status,conclusion --jq '.status + " " + .conclusion') ||
        state="unknown (gh run view failed)"
    case "$state" in
    "completed success")
        # Published: from here nothing takes its tag away.
        pushed=
        pending=
        break
        ;;
    completed*)
        pending=
        jobs=$(run_jobs)
        annotations "$jobs" >&2
        # One GitHub never started ends in failure; one cancelled in the queue
        # was stopped by someone, and is not run again.
        if [ "$state" = "completed failure" ] && never_started "$jobs"; then
            lost="${lost:-; GitHub gave no runner to run} $run"
            if in_time; then
                echo "release: run $run of $NAME $tag was never given a runner: running it again" >&2
                before=$run
                promoted
                live_ref "refs/tags/$tag" || refuse "tag moved before dispatch"
                dispatch
                continue
            fi
        fi
        echo "release: run $run of $NAME $tag ended '$state'$lost" >&2
        gh run view "$run" -R "$TAP" --log-failed >&2 || true
        exit 1
        ;;
    esac
    in_time || {
        echo "release: run $run of $NAME $tag still '$state' after ${limit}s: gh run view $run -R $TAP$lost" >&2
        exit 1
    }
    pause 15
done
live_ref "refs/tags/$tag" || refuse "tag moved during release"
echo "release: $NAME $tag is published ($(($(date +%s) - started))s)"
