# Keep return SSH across desktop logins

The owner asked for “one command on the personal Mac” when retiring ssh-back.sh. ADR 0026 still governs temporary sessions that drain on revocation. That foreground receiver needs Dockhand and existing keys on both Macs. It ends with the session. Keep it for an approved route without remote forwarding.

## A separate lifetime

Run setup and removal only as the holder on the personal Mac. Preview stays local and makes no changes. Apply uses the existing batch SSH path to the approved peer. A loopback reverse forward gives a return path when the peer cannot initiate a direct connection. Leave system Remote Login and Tailscale policy alone.

Bind the holder’s sshd to 127.0.0.1:2222 and allow only public key login as that holder. Other local accounts on the peer can reach its port. Generate the dedicated identity there and return just its public key. Restrict the marked grant to loopback without agent forwarding. Pin the Mac’s key under its lowercase LocalHostName. Refuse to replace or remove a different Mac’s pin. Require the final remote result in stdout because Tailscale SSH can report exit zero on failure.

Reuse the script’s agent labels and host key, moving older state out of ~/.ssh so unencrypted host material lives in ~/.local/state/ssh-back. Launch the installed Dockhand link across Homebrew upgrades. Remove only the named tunnel, marked grant, peer block and pin. Stop sshd after the last tunnel. Report incomplete peer cleanup so the holder can repeat removal.

## Allocation and health

[Two Macs on one account](https://github.com/sunfmin/mac-host/issues/14) competed for offset 96. The holder could not see another UID’s stale listener with lsof. Lock the peer directory across selection and atomic file replacement. Reuse the Mac’s marked port unless overridden. Search DEV_PORT_BASE offsets 96 down to zero, skipping configured ports and failed binds. Leave 97 through 99 reserved. Check fresh forwarding errors during the return login and name the occupied port and --port remedy.

A healthy outer SSH session once hid a stalled forward. Probe the SSH banner through the peer every minute. A slow transfer can delay another handshake. Receiving at least 65536 bytes clears the miss count. Two missed banners stop the tunnel for launchd to restart with a 30 second throttle. Leave an unreachable peer to SSH keepalives.

## Replay

Run `moon test --target native service/back_wbtest.mbt cmd/main/back_wbtest.mbt`. On authorized Macs separately check identity, forwarding policy, agent restart after sleep and login, a slow transfer and both sides of removal.
