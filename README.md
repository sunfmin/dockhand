# dockhand

Dockhand diagnoses network paths on a Mac development host or Linux relay. Each machine keeps its own SQLite store. Operators can also use the authenticated loopback or Tailscale service.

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

Run `dockhand --version` and `dockhand doctor`. `dockhand report` can use hostvitals on Mac. Network checks use `tailscale`, `rex` and `lsof` on PATH. Install `upnpc` for gateway mappings and `conntrack` for Linux relay counters. On-demand throughput uses `iperf3` on both endpoints. The doctor also checks for `optokens`, which is optional for local diagnosis. Backups require optokens on the machine executing the command. See `dockhand backup --help` before setting up the key.

Jobs need `/bin/sh` and a `getconf` executable on PATH. SQLite is bundled. See `dockhand --help` and the [agent skill](skills/dockhand/SKILL.md).

## Develop

With the MoonBit toolchain pinned in [.moon-version](.moon-version), run `. scripts/moon-path && moon build --target native --release cmd/main`. Run `./gate.sh` for the landing checks. Read `tide-cli help all` before changing the CLI or upgrading the generated runtime. Factorium cuts releases automatically from `master`.

## Local scheduler

Run `dockhand service --help` before installing the optional per-user scheduler. It requires a launchd GUI session on macOS or a systemd user manager on Linux. For unattended Linux boots use an account whose manager already starts at boot. The scheduler runs independently of `dockhand serve`.

## Mac setup

See `dockhand mac --help` for the standalone Hexnode bootstrap, installed repairs and permission checks. Use an approved open source Tailscale system daemon and keep console access during setup.

## Rex

Run `dockhand rex --help` before managing a user's default server. This requires Rex on PATH, `ps`, `lsof` and the account's launchd GUI session or systemd user manager. Begin with `dockhand rex inspect`. Run login and pairing directly as the account holder.

## Linux relay

Start with `dockhand relay-host --help` for setup, personal login, capacity and replacement. Lighthouse queries and additive UDP rules require tccli and optokens on the relay.

Read `dockhand relay --help` before handing off any listener. Install Dockhand at a stable, root-owned path. UDP requires systemd, nftables, conntrack, iproute2 and existing IPv4 forwarding. Use Tailscale for peer evidence. DERP requires a compatible derper at `/usr/local/bin/derper`, optokens available to the system manager, OpenSSL, curl, Bash and base64. No command changes ACLs or enables forwarding. See the [isolated relay test](docs/adr/0013-linux-relay.md).

## UDP mappings

Start with `dockhand mapping --help`. The optional lease scheduler needs Python 3.9 or later with its standard library, `lsof`, and `route` on macOS or `ip` on Linux. The acting account must be able to inspect the daemon's IPv4 sockets. Retire any existing renewal job before authorizing handoff.

## Standard Mac accounts

Use `dockhand user --help` from a protected root installation with trusted system tools, externally authenticated SSH and Rex available to standard users. Removal requires suspension and retains the private home.

For versioned tools see `dockhand dev --help`. Install Python 3.9+ and curl on PATH and supply approved archives.
