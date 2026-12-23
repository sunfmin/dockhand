# Reach the Mac login window from the holder's Mac

Use standard Apple Screen Sharing over TCP 5900. The operating Mac could reach a second tailnet through Tailhopper 0.1.5 while its system DNS could not resolve the target. One target login had private Rex off PATH and another lacked it. Keep the connection independent of target Rex, SSH login and the operator API.

## Route and display

Use only the selected route. Direct uses the system resolver. For Tailhopper require one user_enabled entry whose claimed_magic_dns_suffix matches complete labels, or an explicit local SOCKS5 port. Send the full DNS name to the proxy. Validate the 12-byte RFB greeting before forwarding data. A probe ends there. The holder verifies identity, authenticates and checks the desktop in Apple's app.

Launch the system app only from the holder's verified foreground terminal under ADR 0022. Keep the file and web opener separate. For manual use on the same Mac, --url-only skips launch. Bind an ephemeral IPv4 loopback port for one connection, check its UID as in ADR 0026 and close the listener on accept. Allow 60 seconds for the person to connect and 10 seconds for network setup. Leave a quiet session open until disconnect or interruption.

## Evidence

The controller saw SSH-2.0-Tailscale in 218 ms and RFB 003.889 in 266 ms via SOCKS5. A one-connection loopback trial read the greeting including newline in 144 ms and refused a new connection after close (0.19 s total). A separate authorized session with private Rex reached RFB in 0.23 s using `rex -S "$SSH_URI" forward open --url-only --session "$SESSION" --bind 127.0.0.1 vnc://127.0.0.1:5900` and a pinned SSH host alias.

On macOS 27.3.1 the first config probe failed in 0.10 s while --socks-port succeeded in 0.29 s. Replay with `time dockhand here screen "$FQDN" --tailhopper "$HOME/homebrew/var/tailhopper/tailhopper.json" --probe`. Reading user_enabled in place of enabled returned RFB 003.889 in 308 ms. The system app was in Utilities. In Rex, --local refused in 110 ms. With --url-only a same-UID reader got 12 bytes, disconnected and verified exit 0 and a closed port. The three checks took 0.93 s. No login or screen contents were observed.

Replay offline with `. scripts/moon-path && moon test --target native service/holder_wbtest.mbt cmd/main/holder_wbtest.mbt`. Keep authorized Mac trials separate per ADR 0023 and ADR 0024.
