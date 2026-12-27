///|
fn back_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "back",
    group="Run by the account holder",
    request=false,
    text=(
      #|Let an authorized peer SSH back to your personal Mac after login or during a foreground session.
      #|
      #|Run as yourself on the personal Mac, without sudo, --db or --server. Confirm both accounts and the route are approved. For setup use installed Dockhand, /usr/bin/python3 3.9+ and a desktop login. The peer needs a shell and standard macOS tools including OpenSSH and Perl. Check its host key, noninteractive login and permission for loopback remote forwarding first. Use the same SSH destination each time.
      #|
      #|## Keep a return path after login
      #|
      #|    dockhand back setup ana@studio --dry-run
      #|    dockhand back setup ana@studio --apply
      #|    dockhand back status
      #|
      #|Setup and remove preview locally by default. Use --apply to make the change. Setup accepts --port N or --port=N before or after --apply or --dry-run. Example preview {"action":"setup","applied":false,"peer":"ana@studio","alias":"air","local":2222,"port":null,"undo":["dockhand back remove ana@studio --apply"]}. Apply checks the return login, sets applied true, fills port and adds "ssh":"ssh air". From the peer run ssh air using your personal Mac’s lowercased LocalHostName. Check your account and hostname.
      #|
      #|Use a distinct, stable LocalHostName for each Mac. If the peer already pins a different key for that name, check which Mac owns it. Setup and removal leave that pin alone.
      #|
      #|Setup reuses the port in this Mac’s marked peer block, including one chosen with --port. With no assignment it tries the peer’s DEV_PORT_BASE plus 96 down to plus 0, skipping configured ports and listeners. Offsets 97, 98 and 99 are reserved. For a conflict leave the listener alone. Choose another assigned port with dockhand back setup ana@studio --port 20295 --dry-run, then --apply. Supply --port for a new assignment if DEV_PORT_BASE is missing.
      #|
      #|The holder’s sshd accepts public keys for this account on 127.0.0.1:2222. State and logs live in ~/.local/state/ssh-back. Each peer gets a loopback-only, no-agent-forwarding line in ~/.ssh/authorized_keys. Its dedicated ~/.ssh/id_ed25519_back stays on the peer. There, a marked ~/.ssh/config block selects the key and the host pin in ~/.ssh/known_hosts.ssh-back. Other accounts can reach the peer port and still need a valid login key. No system Remote Login or Tailscale change is needed.
      #|
      #|Run setup again to take over ssh-back.sh in place. Keep the installed Dockhand link. LaunchAgents run ssh-back.sshd and one ssh-back.tunnel job per peer at login with a 30 second restart throttle. While asleep or logged out the Mac is unavailable. Each minute the job checks the forwarded SSH banner from the peer. Two misses restart the tunnel. Receiving at least 64 KiB during a check clears the count to protect a busy transfer.
      #|
      #|Status reads local jobs, for example {"sshd":"running","tunnels":[{"peer":"ana@studio","port":20296,"runner":"dockhand","state":"running"}]}. A running job alone cannot confirm a return login. Inspect its log, check trust and rerun setup after interruption. For runner ssh-back.sh or ssh, rerun setup while idle to switch the job.
      #|
      #|Finish active work before dockhand back remove ana@studio --dry-run and dockhand back remove ana@studio --apply. This removes the tunnel, grant, peer block and pin. The last tunnel also stops the personal sshd. Both keys stay for reuse. Expect action remove and remote_removed true on success. If the peer is unreachable, the local removal stands. Follow fix and repeat removal when reachable.
      #|
      #|## Foreground session
      #|
      #|For a temporary session with existing grants, enable creates no keys, configuration or login jobs. It supports draining active work before shutdown.
      #|
      #|Use Dockhand on both Macs with /usr/bin/python3 3.9+, lsof and system OpenSSH. Verify the peer's host key and your existing noninteractive login with ssh -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=yes ana@studio.example.org dockhand --version. Use a real host name and default keys. Check that the peer permits this route. On the personal Mac require an existing holder-owned public-key-only sshd restricted to you and listening exclusively on 127.0.0.1, for example port 2222. Inspect it with lsof -nP -iTCP:2222 -sTCP:LISTEN. Keep host keys pinned and use a dedicated authorized identity on the peer. Stop if these prerequisites are missing.
      #|
      #|Preview dockhand back enable ana@studio.example.org 30096 2222 --dry-run. Choose an unused peer port in your assigned block, conventionally DEV_PORT_BASE plus 96. Replace --dry-run with --authorize after both accounts and ports are approved. Keep this command running. The SSH transport starts dockhand back receive 30096 --authorize on the peer. Receive speaks binary data over SSH and binds IPv4 loopback for one connection at a time. Other UIDs fail the socket owner check. No remote forwarding rule is required.
      #|
      #|In another terminal on the personal Mac run dockhand back status 30096. Example {"peer":"ana@studio.example.org","port":30096,"local":2222,"state":"waiting","id":"…","undo":["dockhand back revoke 30096"]}. When waiting, on the peer run ssh -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o HostKeyAlias=personal -i ~/.ssh/return_key -p 30096 ana@127.0.0.1 with your previously verified alias, login and key. Verify the account and hostname before use.
      #|
      #|## Recover or revoke a foreground session
      #|
      #|Expect starting, connecting, waiting and busy. The listener closes during a session. After logout wait for waiting again. After transport loss retrying precedes reconnection. An interrupted transfer requires its own resume. Check sleep, connectivity, trust, lsof permissions and both versions on repeated failures. On holder_unavailable (exit 1) follow fix. Preserve conflicting listeners and choose a different peer port.
      #|
      #|Review dockhand back revoke 30096 and run its confirm line with the current ID. Draining preserves active work until logout. Ctrl-C also requests shutdown. Check status for stopped. A stopped supervisor leaves inert records under ~/.dockhand/back and no authorization to restart. After interruption check both ports, then authorize again if needed. Leave prior services and aliases intact for rollback.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        required=false,
        help="Return SSH operation.",
        values=[
          ("setup", "Install or update the login jobs and peer alias."),
          ("status", "List login jobs, or inspect one foreground port."),
          ("remove", "Remove one login tunnel and its grant on both sides."),
          ("enable", "Run one foreground connection."),
          ("revoke", "Drain a foreground connection."),
          ("receive", "Internal foreground receiver on the peer."),
          ("tunnel", "Internal runner for the personal Mac’s LaunchAgent."),
        ],
      ),
      @help.Arg::positional(
        "target",
        required=false,
        help="SSH destination for setup, remove, enable and tunnel. Port for receive, revoke or foreground status.",
      ),
      @help.Arg::positional(
        "peer-port",
        required=false,
        help="Peer port for enable or tunnel.",
      ),
      @help.Arg::positional(
        "local-port",
        required=false,
        help="Personal sshd port for enable.",
      ),
      @help.Arg::option("port", help="Select the peer port during setup."),
      @help.Arg::flag("dry-run", help="Preview the change."),
      @help.Arg::flag("apply", help="Apply setup or removal."),
      @help.Arg::flag("authorize", help="Approve a foreground session."),
      @help.Arg::option("confirm", help="Current foreground ID to revoke."),
    ],
  )
}
