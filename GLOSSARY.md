# Network diagnosis

Dockhand distinguishes what a node can reach from where its traffic went.

## Language

**Directed flow** — Traffic from one node and transport endpoint to another. A system Tailscale node and an embedded Rex node on the same host have distinct identities.

**Candidate path** — A transport suggested by an advertisement, connection state or probe. It can differ from the **payload path**.

**Payload path** — The direct, UDP-forwarded or DERP transport observed carrying application bytes for a **directed flow** during a sampling interval.

**VPN detour** — A physical route through a VPN endpoint on the way to the observed transport destination. It can occur on any **payload path**.
