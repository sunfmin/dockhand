# dockhand

Dockhand diagnoses paths on Mac development hosts and Linux relays. Each has its own SQLite store and optional authenticated loopback or Tailscale service.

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
  cp "$base/dockhand" "$HOME/.local/bin/dockhand" &&
  export PATH="$HOME/.local/bin:$PATH"
```

Check `dockhand --version`. Start each host with `dockhand --help`, `dockhand doctor` and `dockhand help onboard`. See `dockhand help operations` for diagnosis, rollback, migration and handoff.

`dockhand report` can use hostvitals on Mac. Network checks use `tailscale`, `rex` and `lsof` on PATH. Install `upnpc` for gateway mappings and `conntrack` for Linux relay counters. On-demand throughput uses `iperf3` on both endpoints. `dockhand doctor` checks for `optokens`, optional for local diagnosis. Backups require optokens on the executing host. See `dockhand backup --help` before setting up the key.

Jobs need `/bin/sh` and `getconf` on PATH. SQLite is bundled. See the [agent skill](skills/dockhand/SKILL.md).

## Develop

With the MoonBit toolchain pinned in [.moon-version](.moon-version), run `. scripts/moon-path && moon build --target native --release cmd/main`. Run `./scripts/fast` with Python 3.11+. For real regressions follow ADR 0024. Read `tide-cli help all` before changing the CLI or upgrading the generated runtime. Factorium cuts releases automatically from `master`.

## Local scheduler

The optional scheduler needs a launchd GUI session or systemd user manager. For unattended Linux boots the manager must start at boot. See `dockhand service --help`.

## Mac setup

See `dockhand mac --help` for Hexnode bootstrap and permission checks. Use an approved open source Tailscale daemon and keep console access.

## Rex

See `dockhand rex --help`. Install Rex, `ps` and `lsof` on PATH. Use the account's GUI session or systemd user manager. The holder logs in and pairs.

## Linux relay

Start with `dockhand relay-host --help` for setup, personal login, capacity and replacement. Lighthouse queries and additive UDP rules require tccli and optokens on the relay.

Read `dockhand relay --help` before handing off any listener. Install Dockhand at a stable, root-owned path. UDP requires systemd, nftables, conntrack, iproute2 and existing IPv4 forwarding. Use Tailscale for peer evidence. DERP requires a compatible derper at `/usr/local/bin/derper`, optokens available to the system manager, OpenSSL, curl, Bash and base64. No command changes ACLs or enables forwarding. See the [isolated relay test](docs/adr/0013-linux-relay.md).

## UDP mappings

Start with `dockhand mapping --help`. The optional lease scheduler needs Python 3.9 or later with its standard library, `lsof`, and `route` on macOS or `ip` on Linux. The acting account must be able to inspect the daemon's IPv4 sockets. Run `dockhand legacy` before takeover. Follow `dockhand mapping --help` to rehearse import, handoff and recovery. Preserve previous jobs until each replacement passes real-machine acceptance.

## Standard Mac accounts

Use `dockhand user --help` from a protected root installation with trusted system tools, externally authenticated SSH and Rex available to standard users. Removal requires suspension and retains the private home.

See `dockhand dev --help` for tools and `dockhand migrate --help` for Mac moves. Both need Python 3.9+. Tools need curl and approved archives. Moves need optokens.

For a personal proxy, start with `dockhand proxy --help` and `dockhand proxy legacy`. After setup and start, try `dockhand proxy run -- npm view npm`. Only clients honoring the proxy environment use this route.
