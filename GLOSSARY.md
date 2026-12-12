# Network diagnosis

Dockhand distinguishes what a node can reach from where its traffic went.

## Language

**Machine** — A physical host that may run several **nodes**, including a system node and one embedded in Rex.

**Node** — A Tailscale identity within one tailnet. Its display name and addresses may change.

**View** — The set of **nodes** visible to one source at one instant, or the reason that observation failed.

**Access path** — A way to address a **node** from a particular **view**. The **payload path** needs separate evidence.

**Directed flow** — Traffic from one node and transport endpoint to another. A system Tailscale node and an embedded Rex node on the same host have distinct identities.

**Candidate path** — A transport suggested by an advertisement, connection state or probe. It can differ from the **payload path**.

**Payload path** — The direct, UDP-forwarded or DERP transport observed carrying application bytes for a **directed flow** during a sampling interval.

**VPN detour** — A physical route through a VPN endpoint on the way to the observed transport destination. It can occur on any **payload path**.
