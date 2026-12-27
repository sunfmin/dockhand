# dockhand

Dockhand diagnoses paths on Mac development hosts and Linux relays. Each has its own SQLite store and optional authenticated loopback or Tailscale service.

## Install

[Homebrew](https://github.com/sunfmin/homebrew-tap) installs a signed, notarized arm64 build for macOS 14+.

```sh
brew install sunfmin/tap/dockhand
```

On Linux save the [release](https://github.com/sunfmin/dockhand/releases) archive and `SHA256SUMS` in a fresh directory. Omit the version’s `v`. Use `x86_64` or `arm64` (aarch64).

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

Start with `dockhand --version`, `dockhand --help`, `dockhand doctor` and `dockhand help onboard`. See `dockhand help operations` for diagnosis, rollback, migration and handoff.

Mac reports can use hostvitals. Put `tailscale`, `rex` and `lsof` on PATH for network checks, `upnpc` for mappings, `conntrack` for Linux relay counters and `iperf3` at both ends for throughput. Backups require `optokens` (see `dockhand backup --help`). Local diagnosis works without it.

Jobs need `/bin/sh` and `getconf` on PATH. SQLite is bundled. See the [agent skill](skills/dockhand/SKILL.md).

## Develop

Read `tide-cli help all` before CLI or runtime changes. Build on MoonBit’s default channel with `. scripts/moon-path && moon build --target native --release cmd/main`. See ADRs 0023 and 0024 for Mac trials and real comparisons.

The `ringmaster` crew shares one directory and branch. The director runs `./scripts/fast` once (Python 3.11+) and pushes `master` directly on success. Track unfinished work in GitHub issues.

Only at the owner’s request, run `sendoff plan dockhand`, review the plan, then run `sendoff run <plan id>` (ADR 0033).

## Local scheduler

Use a launchd GUI session or systemd user manager. For unattended Linux start it at boot. See `dockhand service --help`.

## Mac setup

See `dockhand mac --help` for Hexnode, Settings and permissions. Use an approved open source Tailscale daemon and keep console access.

## Rex

Put Rex, `ps` and `lsof` on PATH. The holder logs in and pairs (`dockhand rex --help`).

## Linux relay

Start with `dockhand relay-host --help` for setup, personal login, capacity and replacement. Lighthouse queries and additive UDP rules require tccli and optokens on the relay.

Read `dockhand relay --help` before handing off any listener. Install Dockhand at a stable, root-owned path. UDP requires systemd, nftables, conntrack, iproute2 and existing IPv4 forwarding. Use Tailscale for peer evidence. DERP requires a compatible derper at `/usr/local/bin/derper`, optokens available to the system manager, OpenSSL, curl, Bash and base64. No command changes ACLs or enables forwarding. See the [isolated relay test](docs/adr/0013-linux-relay.md).

## UDP mappings

Use `dockhand mapping --help` to rehearse import, handoff and recovery. The optional lease scheduler needs Python 3.9+ with its standard library, `lsof` and `route` (macOS) or `ip` (Linux). The account must be able to inspect the daemon’s IPv4 sockets. Run `dockhand legacy` before takeover. Keep old jobs until replacements pass real-machine acceptance.

## Shared Macs

Run `dockhand here status` with system Python 3.9+. See `here --help` for Rex and Mac login with optokens, noVNC, Node 22+ and Playwright Core 1.65.1 with Chromium. See `tools --help` and `proxy --help` for private tools and routing.

Use `dockhand user --help` from a protected root install with trusted system tools, external SSH and shared Rex. Removal requires suspension and keeps the home. See `dev --help` for approved tools and `migrate --help` for moves.

On your personal Mac preview `dockhand back setup ana@studio --dry-run`, then use `--apply` for return SSH at login. Each Mac keeps its peer port. New ports descend from `DEV_PORT_BASE+96` to the base. See `dockhand back --help`.
