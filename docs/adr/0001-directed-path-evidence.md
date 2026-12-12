# Judge the two directions of a connection independently

A Rex connection carried traffic through a UDP forwarder in one direction and directly over IPv6 in the other. A conntrack entry marked ASSURED or a NAT new-flow count would miss that distinction. Keep a timeline of observations for each ordered pair of nodes and transport endpoints.

Only positive application payload deltas establish a payload path. A probe can use a different transport. Conflicting paths in one event and interval leave the path unknown.

Confirm a VPN detour only when both physical legs carry traffic through the specified VPN endpoint in the same event and interval. A single leg supports suspicion. Direct physical traffic to the destination supports bypass, and conflicting observations leave the choice unsettled.

In the synthetic replay, 220 bytes toward the US endpoint and 200 bytes onward to Tokyo support a detour. The same observations offset to overlap by 1 ms could describe separate traffic. Require aligned windows even at the cost of missing a detour when collectors disagree on timing. Byte equality would also reject the aligned example.

Count each attempt only once across sources. A request or transfer takes precedence over a probe label for the same attempt ID. Separate IDs preserve independent probes. Use successful RTTs for the median and nearest-rank p95, sent probes for the loss denominator, and delivered bytes per second for throughput.

Replay the sanitized examples with `. scripts/moon-path && moon test --target native network/evidence -v`.
