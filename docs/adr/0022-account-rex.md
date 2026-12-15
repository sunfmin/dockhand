# Verify shared Rex before activating a Mac account

Check Rex on preview, review and confirmation before reserving a UID or reopening login. This includes migration preparation and interrupted activations. Inspection, retirement and transitions already at their target do not start Rex. They must remain available when it disappears.

## Trust and access

An administrator's Rex can resolve into a private home even through a link in Homebrew. A new UID may have no directory record yet. Search the clean account PATH in order and take the first trusted candidate. Require a root-owned regular file and real ancestor directories with mode 755 or 555 and no ACLs. Allow one root-owned absolute link in a protected directory. For resume also check execute access under the suspended UID.

Verify the native architecture and the signed Rex Server identifier and team before running any candidate. These come from `codesign -dr -` on Rex Server. Copying just the binary out of its bundle failed signature verification because it lost its Info.plist. An administrator can install the intact bundle under /usr/local/libexec and link /usr/local/bin/rex to its Contents/MacOS/rex. Dockhand never installs it. The private pin in ADR 0012 belongs to the acting account and cannot authorize activation.

Check again at apply and launch the verified absolute path under the target UID. This keeps a different executable earlier on PATH from winning a second lookup. A protected installation may still change after confirmation. A late failure leaves the pending reservation for the same identity under ADR 0015.

## Verification

Run the account tests in ADR 0015. The directory service and filesystem observations come from a private fixture. Remove the shared candidate between review and confirmation, check the exported accounts table and watch for UUID allocation, home creation and starts. Repeat with a private link, unsafe permissions, an invalid signature and denied target access. Interrupt setup and retry after restoring Rex.

On macOS run `truefit contract --real rex` with a trusted installation. The private start case uses a temporary HOME and the clean account environment, checks the encoded default endpoint and socket mode, and stops its own process. It measures the launch contract separately from directory permissions.

## Display from a shared host

Account activation says nothing about the display owner. Require the matching console and foreground terminal ancestry for a local action. A background request may have inherited the wrong Rex pane. Have the caller identify the client by its full ID and check membership again at delivery. Replay the two-client case with `. scripts/moon-path && moon test --target native service/holder_wbtest.mbt`. Confirm rendering, forwarding and disconnect behavior with paired devices before handoff.
