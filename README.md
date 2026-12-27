# dockhand

Dockhand diagnoses paths on Mac development hosts and Linux relays. Each has its own SQLite store and optional authenticated loopback or Tailscale service.

## Install

On macOS arm64, install the signed and notarized build from the [Homebrew tap](https://github.com/sunfmin/homebrew-tap).

```sh
brew install sunfmin/tap/dockhand
```

On Linux, put `SHA256SUMS` and the matching archive from the [GitHub release](https://github.com/sunfmin/dockhand/releases) in a fresh directory. Set `version` without the leading `v` and `arch` to `x86_64` or `arm64` (aarch64).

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

`dockhand report` can use hostvitals on Mac. Network checks use `tailscale`, `rex` and `lsof` on PATH. Use `upnpc` for gateway mappings, `conntrack` for Linux relay counters and `iperf3` at both ends for throughput. `dockhand doctor` checks for `optokens`, optional for local diagnosis but required where backups run. See `dockhand backup --help` for key setup.

Jobs need `/bin/sh` and `getconf` on PATH. SQLite is bundled. See the [agent skill](skills/dockhand/SKILL.md).

## Develop

Read `tide-cli help all` before CLI or runtime changes. Build on MoonBit’s default channel with `. scripts/moon-path && moon build --target native --release cmd/main`. See ADRs 0023 and 0024 for Mac trials and real comparisons.

The `ringmaster` crew shares one directory and branch. The director runs `./scripts/fast` once (Python 3.11+) and pushes `master` directly on success. Track unfinished work in GitHub issues.

Release only at the owner’s request via `packaging/release.sh` (`cut` then `wait`) and the `sunfmin/homebrew-tap` workflow.

## Local scheduler

Use a launchd GUI session or systemd user manager. For unattended Linux start it at boot. See `dockhand service --help`.

## Mac setup

See `dockhand mac --help` for Hexnode, Settings and permissions. Use an approved open source Tailscale daemon and keep console access.

## Rex

See `dockhand rex --help`. Put Rex, `ps` and `lsof` on PATH in the session. The holder logs in and pairs.

## Linux relay

Start with `dockhand relay-host --help` for setup, personal login, capacity and replacement. Lighthouse queries and additive UDP rules require tccli and optokens on the relay.

Read `dockhand relay --help` before handing off any listener. Install Dockhand at a stable, root-owned path. UDP requires systemd, nftables, conntrack, iproute2 and existing IPv4 forwarding. Use Tailscale for peer evidence. DERP requires a compatible derper at `/usr/local/bin/derper`, optokens available to the system manager, OpenSSL, curl, Bash and base64. No command changes ACLs or enables forwarding. See the [isolated relay test](docs/adr/0013-linux-relay.md).

## UDP mappings

Use `dockhand mapping --help` to rehearse import, handoff and recovery. The optional lease scheduler needs Python 3.9+ with its standard library, `lsof` and `route` (macOS) or `ip` (Linux). The account must be able to inspect the daemon’s IPv4 sockets. Run `dockhand legacy` before takeover. Keep old jobs until replacements pass real-machine acceptance.

## Shared Macs

Run `dockhand here status` with system Python 3.9+. See `here --help` for Rex and Mac login with optokens, noVNC, Node 22+ and Playwright Core 1.65.1 with Chromium. See `tools --help`, `proxy --help` and `back --help` for private tools, routing and return SSH.

Use `dockhand user --help` from a protected root installation with trusted system tools, external SSH and shared Rex. Removal requires suspension and retains the home. See `dockhand dev --help` for approved tools and `dockhand migrate --help` for moves.
