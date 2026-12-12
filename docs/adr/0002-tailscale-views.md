# Identify nodes within an observer's tailnet

A system node and a Rex node can share one Mac while belonging to different tailnets. Discovery reads only the active local observer with `tailscale status --json`. Callers supply additional authorized views and choose the inclusive time window. Each observer needs a distinct source label. Its latest attempt replaces its previous view, even on failure. Input order breaks ties.

A node key pairs `CurrentTailnet.StableID` with the row's `ID`. Names can collide or change. Discovery links nodes on one machine only with a current local service attestation or explicit confirmation from the caller. A link preserves both identities. An absent node has unknown presence.

## What status can establish

On Tailscale 1.106.5 both IDs were strings. We observed a populated `Relay` alongside a current endpoint and also on inactive peers. Discovery never treats `Relay` as evidence of the actual route. Addresses from `TailscaleIPs` remain candidates scoped to their observer.

Repeat the observation without printing identities. For the failure cases, the contract runs the installed CLI against a temporary local socket. The success case reads the authorized daemon.

```sh
tailscale status --json | jq '{
  network:(.CurrentTailnet.StableID | type), node:(.Self.ID | type),
  relay_and_endpoint:any(.Peer[]; .Relay != "" and .CurAddr != ""),
  relay_while_inactive:any(.Peer[]; .Relay != "" and .Active == false)
}'
truefit contract --real tailscale
. scripts/moon-path
DOCKHAND_LIVE_TAILSCALE=1 moon test --target native discovery/local -v
```
