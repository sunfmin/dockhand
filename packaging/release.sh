#!/bin/sh
# sendoff and the tap call build for the Mac arm64 binary and formula.
# The gate also runs dry for the development version. Dockhand’s tag
# workflow uses verify, binary and publish for the two Linux archives.
set -eu
cd "$(dirname "$0")/.."

NAME=$(sed -n 's/^name = "\(.*\)"$/\1/p' moon.mod)
NAME=${NAME##*/}
# The formula's class: the name in CamelCase, as Homebrew names it.
CLASS=$(printf '%s\n' "$NAME" | awk -F- '{ for (i = 1; i <= NF; i++) printf "%s%s", toupper(substr($i, 1, 1)), substr($i, 2) }')
SLUG=sunfmin/dockhand
URL=https://github.com/$SLUG
TAP=sunfmin/homebrew-tap
MACOS_MIN=14.0
export GH_HOST=github.com
# The binary's version, written by cmd/main's pre-build. moon runs it again
# only when the stamp is missing (its input is moon.mod), so build removes a
# stamp that is not the one this build wants, and a release's build removes
# its own after: a development build on an unchanged tree reuses the last
# one.
STAMP=cmd/main/version.mbt

usage() {
    echo "usage: release.sh build <vX.Y.Z[-pre]> <outdir> | binary <vX.Y.Z[-pre]> <outdir> | verify <vX.Y.Z> | publish <vX.Y.Z> <dir> | dry [<outdir>]" >&2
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

# Master can advance after the tag, so an ancestor of its tip is valid.
on_master() {
    [ "$NAME" = dockhand ] || refuse "wrong package"
    case "$(git remote get-url --all origin)" in
    "$URL"|"$URL.git") ;;
    *) refuse "unexpected Dockhand origin" ;;
    esac
    changes=$(git status --porcelain)
    [ -z "$changes" ] || refuse "dirty Dockhand checkout"
    [ "$(git rev-parse HEAD)" = "$head" ] || refuse "checkout changed during build"
    git fetch --quiet --no-tags --refmap= origin refs/heads/master ||
        refuse "cannot read Dockhand master"
    git merge-base --is-ancestor "$head" FETCH_HEAD ||
        refuse "$head is not on Dockhand master"
}

# The tap runs on its own main and checks out Dockhand in a second tree.
# Linux runs on the pushed tag itself.
workflow() {
    [ "${GITHUB_REPOSITORY:-}" = "$1" ] && [ "${GITHUB_EVENT_NAME:-}" = "$2" ] &&
        [ "${GITHUB_RUN_ATTEMPT:-}" = 1 ] && [ "${GITHUB_REF:-}" = "$3" ] &&
        [ "${GITHUB_WORKFLOW_REF:-}" = "$1/.github/workflows/release.yml@$3" ] &&
        [ "${GITHUB_WORKFLOW_SHA:-}" = "$4" ] && [ "${GITHUB_SHA:-}" = "$4" ] ||
        refuse "unexpected release workflow or revision"
}

consumer() {
    on_master
    ref=refs/tags/$1
    # sendoff pushes annotated tags. Compare the commits on both sides.
    [ "$(git rev-parse "$ref^{commit}")" = "$head" ] || refuse "wrong local tag"
    git fetch --quiet --no-tags --refmap= origin "$ref" || refuse "cannot read $ref"
    [ "$(git rev-parse 'FETCH_HEAD^{commit}')" = "$head" ] || refuse "$ref moved on origin"
    if [ "$2" = tap ]; then
        [ "${REPO:-}" = "$NAME" ] && [ "${TAG:-}" = "$1" ] && [ "${ARCHS:-}" = arm64 ] ||
            refuse "unexpected tap inputs"
        tap_head=$(git -C "$GITHUB_WORKSPACE/tap" rev-parse HEAD)
        workflow "$TAP" workflow_dispatch refs/heads/main "$tap_head"
    else
        workflow "$SLUG" push "$ref" "$head"
    fi
}

# binary <release or empty> <outdir> [target-dir]: `<name>` in <outdir>, or
# `<name>.exe` on Windows; answers (in $version) the version it says, and (in
# $bin) its path. An empty release builds the development form.
binary() {
    if [ -n "$1" ]; then export RELEASE_VERSION="$1"; else unset RELEASE_VERSION; fi
    mkdir -p "$2"
    sh scripts/version.sh moon.mod "$2/version.mbt"
    cmp -s "$2/version.mbt" "$STAMP" || rm -f "$STAMP"
    rm -f "$2/version.mbt"
    built=$(moon build --target native --release ${3:+--target-dir "$3"} cmd/main) || {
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

# Moon reuses runtime objects across deployment targets. Keep the Mac
# package apart from ordinary native builds, even for a dry run.
mac_binary() {
    export MACOSX_DEPLOYMENT_TARGET=$MACOS_MIN
    binary "$1" "$2" "_build/macos-$MACOS_MIN"
    archs=$(lipo -archs "$bin")
    [ "$archs" = arm64 ] || refuse "$bin holds '$archs', expected arm64"
    info=$(vtool -show-build "$bin")
    minos=$(printf '%s\n' "$info" | awk '$1 == "minos" { print $2 }')
    [ "$minos" = "$MACOS_MIN" ] || refuse "$bin has minos '$minos', expected $MACOS_MIN"
    # A stale runtime can import the macOS 26 symbol even at the right minos.
    imports=$(nm -u "$bin")
    if printf '%s\n' "$imports" | grep -qx '_posix_spawn_file_actions_addchdir'; then
        refuse "$bin imports _posix_spawn_file_actions_addchdir, which requires macOS 26"
    fi
}

# build <release or empty> <outdir>: the macOS arm64 binary and the formula
# in <outdir>; answers (in $version) the version the binary says. An empty
# release builds the development form. The formula's desc and agent lines are
# checked first, before anything is built.
build() {
    described
    for_agents
    mac_binary "$1" "$2"
    cat >"$2/$NAME.rb" <<FORMULA
class $CLASS < Formula
${agent}  desc "$desc"
  homepage "$URL"
  url "@URL@"
  sha256 "@SHA256@"
  version "$version"

  depends_on arch: :arm64
  depends_on macos: :sonoma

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
                --notes "$NAME ${1#v} for Linux (x86_64, arm64). On macOS $MACOS_MIN or later (arm64), run \`brew install sunfmin/tap/$NAME\` for the signed, notarized build." \
                -- "$x86" "$arm" SHA256SUMS
        fi
    )
    # An upload leaves a draft a draft: published here, on its tag.
    gh release edit "$1" --verify-tag --draft=false >/dev/null
}

toolchain() {
    . scripts/moon-path
    echo "release: $TIDE_CLI_MOON, moonc $TIDE_CLI_MOONC" >&2
}

case "${1:-}" in
build)
    [ $# -eq 3 ] || usage
    check_tag "$2" pre
    if [ -n "${GITHUB_ACTIONS:-}${GITHUB_REPOSITORY:-}" ]; then
        check_tag "$2"
        head=$(git rev-parse HEAD)
        consumer "$2" tap
        toolchain
        build "${2#v}" "$3"
        consumer "$2" tap
    else
        # The gate exports its toolchain. Standalone sendoff checks use
        # the installed moon without contacting the channel.
        PATH="$PATH:${MOON_HOME:-$HOME/.moon}/bin"
        build "${2#v}" "$3"
    fi
    echo "release: built $NAME $version, arm64, in $3"
    ;;
binary)
    [ $# -eq 3 ] || usage
    check_tag "$2" pre
    toolchain
    case $(uname -s) in
    Darwin) mac_binary "${2#v}" "$3" ;;
    *) binary "${2#v}" "$3" ;;
    esac
    echo "release: built $bin, $NAME $version"
    ;;
verify)
    [ $# -eq 2 ] || usage
    check_tag "$2"
    head=$(git rev-parse HEAD)
    consumer "$2" linux
    ;;
publish)
    [ $# -eq 3 ] || usage
    check_tag "$2"
    [ "${GH_REPO:-}" = "$SLUG" ] || refuse "wrong publication target"
    head=$(git rev-parse HEAD)
    consumer "$2" linux
    publish "$2" "$3"
    echo "release: published $NAME $2"
    ;;
dry)
    [ $# -le 2 ] || usage
    toolchain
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
    ;;
*) usage ;;
esac
