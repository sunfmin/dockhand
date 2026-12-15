///|
fn back_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "back",
    group="Run by the account holder",
    text=(
      #|Manage a temporary return SSH connection between two Macs you own and have authorized. Run as the holder on the personal Mac, without --db or --server. This is a foreground job. It creates no keys, grants, SSH configuration or login jobs.
      #|
      #|## Before connecting
      #|
      #|Use Dockhand on both Macs with /usr/bin/python3 3.9+, lsof and system OpenSSH. Verify the peer's host key and your existing noninteractive login with ssh -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=yes ana@studio.example.org dockhand --version. Use a real host name and default keys. Check that the peer permits this route. On the personal Mac require an existing holder-owned public-key-only sshd restricted to you and listening exclusively on 127.0.0.1, for example port 2222. Inspect it with lsof -nP -iTCP:2222 -sTCP:LISTEN. Keep host keys pinned and use a dedicated authorized identity on the peer. Stop if these prerequisites are missing.
      #|
      #|## Connect
      #|
      #|Preview dockhand back enable ana@studio.example.org 30096 2222 --dry-run. Choose an unused peer port in your assigned block, conventionally DEV_PORT_BASE plus 96. Replace --dry-run with --authorize after both accounts and ports are approved. Keep this command running. The SSH transport starts dockhand back receive 30096 --authorize on the peer. Receive speaks binary data over SSH and binds IPv4 loopback for one connection at a time. Other UIDs fail the socket owner check. No remote forwarding rule is required.
      #|
      #|In another terminal on the personal Mac run dockhand back status 30096. Example {"peer":"ana@studio.example.org","port":30096,"local":2222,"state":"waiting","id":"…","undo":["dockhand back revoke 30096"]}. When waiting, on the peer run ssh -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o HostKeyAlias=personal -i ~/.ssh/return_key -p 30096 ana@127.0.0.1 with your previously verified alias, login and key. Verify the account and hostname before use.
      #|
      #|## Recover or revoke
      #|
      #|Expect starting, connecting, waiting and busy. The listener closes during a session. After logout wait for waiting again. After transport loss retrying precedes reconnection. An interrupted transfer requires its own resume. Check sleep, connectivity, trust, lsof permissions and both versions on repeated failures. On holder_unavailable (exit 1) follow fix. Preserve conflicting listeners and choose a different peer port.
      #|
      #|Review dockhand back revoke 30096 and run its confirm line with the current ID. Draining preserves active work until logout. Ctrl-C also requests shutdown. Check status for stopped. A stopped supervisor leaves inert records under ~/.dockhand/back and no authorization to restart. After interruption check both ports, then authorize again if needed. Leave prior services and aliases intact for rollback.
    ),
  )
}
