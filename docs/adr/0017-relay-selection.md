# Offer measured relay entries without pinning traffic

Plan one receiving node at a time. The caller joins authorized observations, keeps the previous advertisements and returns with readbacks. Each host retains its own SQLite intent. Reconcile an interrupted step from that host before continuing. The planner never writes to a service.

## Evidence

In isolated replay Tokyo replied in 22 and 24 ms against 110 and 115 ms on the incumbent. Replacing the second reply with 98 ms left the historical mean attractive but the improvement unreliable. Require a fifth off the incumbent score both in aggregate and on two fresh replies. This margin is a policy choice. Charge a second times the loss fraction on top of mean reply time. Two successive losses bypass the hold. Use six patrol intervals of history, with a fresh check in the last five minutes. An unlabelled relay probe cannot rank named entries.

Publish only after fresh inbound verification and a bidirectional payload baseline. A matching listener without a reply left the experiment at verification. Compare the complete ordered readback against the decision at publication. Preserve direct discovery, healthy alternatives and default DERP. Tailscale chooses live paths. In the replay a Tokyo probe succeeded while outbound bytes travelled by DERP and return bytes were direct. Recheck the VPN legs separately.

## Authority and failure

The installed `tailscale set --help` describes static endpoints for a relay server. `rex server tailscale --help` offers no forwarded endpoint setter. Leave the compare and replace operation to a caller with a supported publisher. Missing authority blocks that change. Require the ordinary guarded Rex restart for activation when necessary. The isolated manager returned waiting when work appeared between evaluation and preview.

Rollback removes only listeners created by this operation, newest first. Restore prior advertisements and reactivate them before listener removal. A failed request during retest triggers rollback even when a probe succeeded. Reconcile actual instance and listener ownership again before applying any compensation.

## Repeat

Run `. scripts/moon-path && moon test --target native cmd/main/plan_wbtest.mbt -v`. Use `dockhand help paths` and pipe a fresh snapshot to `dockhand network plan -` after each step. Check each relay with `dockhand relay inspect PORT` and work with `dockhand rex inspect`. For isolated UDP and DERP transport tests follow the disposable guest procedure in [relay ownership](0013-linux-relay.md).
