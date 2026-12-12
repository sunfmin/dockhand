# dockhand

Dockhand checks network diagnostic prerequisites on a Mac development host or Linux relay. Each machine keeps its own SQLite store. Operators can also use the authenticated loopback service.

## Install

On macOS arm64, install the signed and notarized build from the [Homebrew tap](https://github.com/sunfmin/homebrew-tap).

```sh
brew install sunfmin/tap/dockhand
```

On Linux, download `SHA256SUMS` and the matching archive from the [same GitHub release](https://github.com/sunfmin/dockhand/releases). Choose `linux-x86_64` for x86_64 or `linux-arm64` for aarch64. In a fresh directory with those two files, set the version without the leading `v` and the architecture to match the archive.

```sh
version=0.1.0
arch=x86_64
base=dockhand-$version-linux-$arch
awk -v file="$base.tar.gz" '$2 == file' SHA256SUMS | sha256sum -c - &&
  tar -xzf "$base.tar.gz" &&
  mkdir -p "$HOME/.local/bin" &&
  cp "$base/dockhand" "$HOME/.local/bin/dockhand"
export PATH="$HOME/.local/bin:$PATH"
```

Run `dockhand --version` and `dockhand doctor`. The doctor looks for `tailscale`, `rex` and `optokens` on PATH. Install those separately on the machine that runs the checks. Jobs also need `/bin/sh` and a `getconf` executable on PATH. SQLite is bundled. See `dockhand --help` and the [agent skill](skills/dockhand/SKILL.md).

## Develop

With the MoonBit toolchain pinned in [.moon-version](.moon-version), run `. scripts/moon-path && moon build --target native --release cmd/main`. Run `./gate.sh` for the landing checks. Read `tide-cli help all` before changing the CLI or upgrading the generated runtime. Factorium cuts releases automatically from `master`.
