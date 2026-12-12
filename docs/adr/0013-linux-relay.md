# Review relay ownership one listener at a time

SQLite binds a UDP listener to a fixed destination, a reporting credential and node, or a Rex identity and system listener. Reports require the live viewer credential approved for that port and an exact online endpoint. Rex needs a unique online stable identity and the system public IP. Both nodes must share the observer’s Tailscale user. Losing evidence withdraws the affected translation. A shared public address alone grants nothing.

## Handoff

Inspect first. Leave existing managers, global forwarding and access policy to the operator. Compare the full owned units and tables before replacement. A timer replays SQLite intent after boot. Record pending work before changing the host. A failed apply or the next sync after interruption restores the prior intent. Sessions already retired cannot be reconstructed.

Use one nft transaction and match both original and reply sockets when retiring flows. In the withdrawal experiment the first datagram after reinstatement timed out. Running `conntrack -L -p udp --orig-port-dst 41001` during withdrawal showed an unreplied tuple with the local listener as reply source. Retire that tuple on activation. Reuse the client socket address across the transition to detect regressions.

## Fallback

Explicit access policy and a pinned certificate precede DERP activation. The system manager loads the private material from optokens into transient credentials. Inspect the live service separately from the distributed map. The DERP map needs the reviewed pin and retained defaults. A probe or a map cannot establish application transport.

## Repeat in isolation

Use a fresh disposable Ubuntu VM with no published ports or host mounts. Provide the README dependencies, Python 3 and Go. Install the native Dockhand binary and derper in /usr/local/bin. Build the lab probe from the checkout with a temporary Go module. For example, with the checkout path in SRC, run the following inside the guest as root.

```sh
cd "$(mktemp -d)"
go mod init lab
go get tailscale.com@v1.104.4
go build -mod=mod -o /usr/local/bin/derper tailscale.com/cmd/derper
go build -mod=mod -o /usr/local/bin/probe "$SRC/tests/derp-transfer.go"
touch /root/disposable-relay-lab
"$SRC/tests/relay-lab"
"$SRC/tests/relay-linux"
```

The fixture supplies synthetic netmaps and temporary credentials, enables forwarding and creates two network namespaces. The test exercises real systemd, nft, conntrack, STUN, UDP request and reply, and bidirectional DERP payload after UDP times out. Reboot the guest, run `tests/relay-linux after-boot` from the checkout and destroy the guest. This verifies isolated fallback capability. Client path selection needs separate payload evidence.
