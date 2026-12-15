# Return over a holder session

An existing public key grant and a private loopback sshd on the personal Mac are prerequisites. A system daemon could expose additional accounts. Check the dedicated listener and its process again after connecting. Use a fixed Dockhand receiver over batch OpenSSH with strict host checking. The receiver string carries a validated numeric port. Bind there directly to IPv4 loopback to avoid inherited forwarding policy and verify the connecting socket belongs to that account. The caller supplies the approved peer.

## Drain and retry

Use one foreground supervisor per peer port and one session at a time. A held directory lock distinguishes live work from old observations. Bind revocation to a fresh ID. Stop taking work on revocation and drain the current session to disconnect. Activity is the connection lifetime, so a quiet editor survives without guessing from byte counts. On loss, OpenSSH probes at 15 seconds with three unanswered probes allowed. Retry a failed transport after ten seconds. An occupied port ends the attempt.

## Evidence

Replay with `. scripts/moon-path && moon test --target native service/holder_wbtest.mbt`. The isolated peer uses pipes and ephemeral loopback sockets. The first failed transport was retried and a conflicting bind preserved the existing listener. Interrupting a waiting supervisor freed the lock. After reconnecting, a stale revoke failed and a live transfer continued through drain. Test authentication, port ownership, sleep and login again on authorized devices before considering a handoff.
