# Keep desktop evidence with the account holder

Run `dockhand mac desktop status` in the target login over SSH. Keep the result outside the machine report and HTTP requests. A GUI login can exist while ADR 0022 refuses foreground delivery. Reuse the foreground test unchanged. A console owned by another UID reveals neither that identity nor its lock bit.

## Independent observations

On macOS 27.3.1 a background Rex shell had console self, a GUI domain and here.desktop false. Compare `dockhand here status` with `launchctl print gui/$(id -u) >/dev/null`. The lock bit requires a unique on-console record for this UID with login complete. The root dictionary from `/usr/sbin/ioreg -a -l -d 1` carried IOConsoleUsers. The console name lookup lacked lock evidence. Two plist checks took 0.07 s. Keep missing evidence unknown.

Read launchd before opening the loopback socket. With the system job reporting not running, a 12-byte RFB 003.889 greeting arrived in 0.01 s. Allow one second across connect and fragmented reads at 127.0.0.1 port 5900. Close without sending data. Neither a local greeting nor the grants from ADR 0010 prove remote access, authentication or control.

Peekaboo 3.2.1 selected local and reported screen recording alone. Compare `peekaboo bridge status --json` and `peekaboo permissions status --json` privately. An omitted permission stays unknown. Keep device trials separate from release per ADR 0023.

## Replay

Use `. scripts/moon-path && moon test --target native cmd/main/desktop_wbtest.mbt cmd/main/permission_wbtest.mbt service/holder_wbtest.mbt`. Simulate the login window, another console, conflicting lock records, a partial banner and missing tools before comparing on an authorized device.
