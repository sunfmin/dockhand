# Diagnose a pair without retaining its identity

On an authorized Mac, Rex 1.0.1 reported a running embedded node and a Unix control listener. Its process had two distinct unconnected UDP ports. Selecting one from the service address would hide a possible mapping problem. Keep the visible set, with a separate set for system Tailscale. A later disjoint set on the same side suggests drift.

Only a complete gateway listing can establish a missing UPnP mapping. Match the LAN client and internal UDP port, allowing a different external port. A synthetic listing maps 6200 to 4200. Removing the final IGD 713 marker leaves enumeration uncertain. An absent lease says nothing about IPv6 reachability.

The caller assigns sides to one pair and joins matching socket observations on a common clock. Local snapshots never establish a payload path. In replay, 140 original bytes and 70 reply bytes in an assured connection still lack payload attribution. Recommend a scoped DIRECT rule only for a confirmed VPN detour.

Use the local Unix server with autostart disabled. Drop inherited server selectors and credentials. Export ports, coarse status, timing and counters without raw addresses, accounts or command diagnostics. Recheck on an authorized machine with the following commands, which print aggregate results.

```sh
env -i HOME="$HOME" PATH="$PATH" rex --autostart=false --timeout 1s server status --json |
  jq -r 'select(.endpoint | startswith("unix:")) | .pid' |
  while read -r pid; do
    lsof -nP -a -p "$pid" -iUDP -Fn |
      awk '/^n/ && !/->/ {sub(/^.*:/,""); print}' | sort -u | wc -l
  done
dockhand network diagnose "$peer" | jq '.observations' |
  dockhand network replay - | jq '[.directions[].path]'
. scripts/moon-path
moon test --target native cmd/main/network_wbtest.mbt network -v
```

On macOS the sleeping Tailscale fixture inherited an output pipe when probes started together. Rex finished within 230 ms, but its reader waited for EOF and timed out after 2,002 ms. The native runtime sets close-on-exec after creating the pipe. Serialize only the launch step so another probe cannot inherit the writer. Drain both streams and wait for each process concurrently within the existing deadlines.

On macOS, lsof can exit 1 with valid rows when one of two command names is absent. That status cannot distinguish a partial match from a failed inspection. Run separate queries in parallel so each has its own status and neither lists unrelated sockets. Keep the distinct unconnected UDP ports from successful probes only. No verified listener means unknown. If Tailscale status or one socket probe times out, retain the independent readings.

Compare statuses and row counts on an authorized Mac with one backend running.

```sh
measure_udp_listeners() {
  rc=0
  rows=$(lsof -nP -a "$@" -iUDP -Fn) || rc=$?
  printf '%s\n' "$rows" | awk -v rc="$rc" '/^n/ && !/->/ {n++} END {print rc,n+0}'
}
measure_udp_listeners -c tailscaled -c IPNExtension
measure_udp_listeners -c tailscaled
measure_udp_listeners -c IPNExtension
```
