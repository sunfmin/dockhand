# Recheck Mac access after setup

Hexnode can run Bash before the package manager or Dockhand exists. Generate a standalone script and use that same program after installation. Inspect live state on each pass. The installed owner reviews repairs through the local SQLite plan and audit. The system LaunchDaemon loads at boot. The per-user scheduler still needs a GUI login.

## Preserve access

Setup never stops a daemon or takes over a remote session. Loading a staged daemon requires launchd to report it missing. The firewall exception follows the running program. A managed Mac refused command-line firewall control even for the help request. Recheck with `/usr/libexec/ApplicationFirewall/socketfilterfw --help`. Keep global changes in MDM or at the console.

[Tailscale SSH](https://tailscale.com/docs/features/tailscale-ssh) takes over tailnet port 22. Have the operator verify a separate way in, review access rules, drain sessions and complete interactive login. Local evidence covers the SSH preference. The caller verifies a new remote session independently.

## Permission evidence

Only a matching live grant satisfies Full Disk Access. [Apple PPPC](https://support.apple.com/guide/deployment/dep38df53c2a/web) binds a path and code requirement. Keep stable profile identifiers for replacement. Read the signed requirement again after an upgrade and compare the compiled bytes with the authorized TCC row. Screen capture and input control have separate rows. An unreadable row remains pending.

On macOS, `printf 'identifier "sample"' | csreq -r- -b /dev/stdout | od -An -tx1` produced a binary requirement beginning with `fa de 0c 00`. Use the pipe because a dash as output created a file. The isolated upgrade kept the daemon path and changed its requirement. Recheck with `. scripts/moon-path && moon test --target native cmd/main/mac_wbtest.mbt`.

## Scoped queries

Accept a grant from tccutil when exit 0 agrees with granted. On managed macOS 27.3.1, `/usr/bin/tccutil --info` exited 64 and advertised `list -s SERVICE -b BUNDLE_ID`. Exit 1 with denied also covered a missing app and a misspelled service. Restrict names and report not_granted. Exit 2 with limited leaves setup pending. Five probes took 0.16 s. Keep the existing two-second limit per probe.

On 27.2 the same help exit named reset alone. In that case retain the system database check for Screen Sharing. Use `-batch -noheader -list` because SQLite printed a boxed table despite `-readonly -init /dev/null`. A failed list leaves a gap. Compare `dockhand mac permission ScreenCapture com.apple.screensharing.agent` and its PostEvent equivalent with `dockhand mac check desk` and `dockhand report | jq .permissions`.

Retest `truefit contract --real mac` for `regression-unregistered-bundle` on macOS 27.3.1 — not run. The control session observed 1 and denied for an unregistered bundle. Replay the synthetic bundle on a Mac offering list.
