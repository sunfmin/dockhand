# Renew local UDP leases without replacing listeners

A wildcard IPv4 test socket produced one PID and one unconnected name under `lsof -nP -a -p PID -i4UDP -Fn`. A second listener made selection ambiguous. Require a single binding for the manager PID. Check the managed Rex unit, identity and Unix socket as well. Missing permission means unknown.

## Ownership

Only a confirmed handoff enables renewal. Keep separate SQLite intent and random description tags per account and node. Hold the Rex replacement lock through renewal and release. Observe while the previous renewal task exists or its state is unknown. Recheck the listener, route and previous task before writing. Never replace a conflicting entry. A matching address alone cannot identify a writer. UPnP has no compare and swap, so exclude independent writers during handoff.

Read the current IPv4 route and discover the control URL each time. Constrain both HTTP requests to that gateway. A simulated reboot changed the control path and removed the entry. Specific lookup fault 714 establishes absence at the queried UDP port. Require 713 to finish generic enumeration. Ignore incomplete lists. Probe NAT-PMP and PCP without requesting a mapping. Neither probe proves ownership of an existing lease. Use isolated Python standard library sockets and XML parsing because a listing alone lacks a checked write and readback.

## Timing and evidence

Request 180 seconds. A gateway granting 12 seconds would expire before the reference renewal interval of 45 seconds. Use the smaller of that interval and one third of the returned lifetime, with a one second floor. Back off failed attempts independently up to 40 seconds. Let obsolete entries expire, including when a fixed port must move to another listener. For a known 4:8:4 MAP-E allocation, select the high block of the supplied port set. An arbitrary advertised port cannot establish that allocation.

A confirmed mapping never establishes reachability. The isolated router forwarded an inbound datagram and its reply after rediscovery without replacing the listening process. Recheck with `. scripts/moon-path && moon test --target native cmd/main/mapping_wbtest.mbt`. Inspect live state with `dockhand mapping inspect rex`. For a real path collect attributed payload observations on both sides and run `dockhand network replay -` with the joined observations.
