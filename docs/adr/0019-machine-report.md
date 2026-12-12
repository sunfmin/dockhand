# Read one machine per report

An installed startup job and a tool in an account home say little about the current process table. The earlier root report assumes access to other homes and logs. Use the executing account's observations instead. The caller keeps its own machine label and combines versioned answers outside Dockhand.

## Measurements

On a Mac, `hostvitals now --seconds 1 --top 1` returned the complete process array alongside a limited ranking. Several rows lacked a CPU baseline. Count these separately from measured CPU and keep their resident bytes. Recheck with `hostvitals now --seconds 1 --top 1 | jq '[.processes[] | select(.cpu_percent == null)] | length'`. A running agent executable shows presence. Rex session, client and descendant counts describe work separately.

Two simultaneous Rex status reads on a Mac produced a timeout alongside a successful activity snapshot. Share the initial read and retain Rex's instance check after enumeration. Recheck with `dockhand report | jq '[.network.rex,.rex.socket,.rex.work.reason]'`. A timeout remains unknown. Linux uses procfs and ps. Load, memory pressure and CPU percentages have different units and stay separate.

## Visibility and failure

Only an owner receives per-UID resource and installation rows. Process names outside the agent allowlist, command lines, login fields, addresses and raw collector diagnostics have no place in the answer. Use a current SQLite snapshot for recorded attempts, patrol history, incidents and retry state. Release the snapshot before probing relay listeners. No collector failure calls for repair during this read.

Repeat the two platform samples, denied access, authenticated roles, malformed receipts and missing store cases with `. scripts/moon-path && moon test --target native cmd/main/report_wbtest.mbt`.
