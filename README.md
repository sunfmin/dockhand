# dockhand

Dockhand diagnoses network paths on a Mac development host or Linux relay. Each machine keeps its own SQLite store. Operators can also use the authenticated loopback service.

## Build and use

With the MoonBit toolchain pinned in [.moon-version](.moon-version), run `. scripts/moon-path && moon build --target native --release cmd/main`. Install the printed executable as `dockhand` on your PATH. Network checks use Tailscale, Rex and lsof. Install upnpc for gateway mappings and conntrack for Linux relay counters. Local diagnosis works without optokens.

Start with `dockhand --help` and `dockhand doctor`. The [agent skill](skills/dockhand/SKILL.md) points to the same manual.

## Develop

Run `./gate.sh` for the landing checks. Read `tide-cli help all` before changing the CLI or upgrading the generated runtime.
