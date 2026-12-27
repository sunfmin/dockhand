---
name: dockhand
description: Use when showing the user a file, installing without sudo on a shared Mac, or diagnosing a slow Mac, network, Tailscale or Rex.
---

# Dockhand

For a fresh host follow [Install](../../README.md#install). Run `dockhand --help` first, `dockhand doctor` on each host and `dockhand <command> --help` before first use.

Follow `dockhand help onboard` for a Mac development host or Linux relay through login, MDM and local acceptance. Keep each plan on its issuing host and account.

For a slow Mac or network (Mac Studio 网速慢、网络变慢), start with `dockhand report`. Use `dockhand help operations` to compare paths across networks, protect active work, add or roll back relays, migrate employees and hand verified results to the crew director.

On a shared Mac run `dockhand here status` before desktop or clipboard access. In the holder’s login see `dockhand here --help` for files and localhost pages via Rex, `dockhand tools --help` for private Homebrew, runtime upgrades and PATH fixes, and `dockhand proxy --help` for personal proxies. Check `dockhand legacy` before any handoff.

For authorized return SSH, work on the personal Mac as its user. Read `dockhand back --help`. Preview `dockhand back setup PEER --dry-run` and use `--apply` after review to take over ssh-back.sh or install fresh. The peer needs no Dockhand. Check `dockhand back status` and try the returned SSH alias from the peer. Preview `dockhand back remove PEER` before removal. Use `back enable` for a foreground session with existing keys instead.
