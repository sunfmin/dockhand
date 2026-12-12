///|
fn relay_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "relay",
    group="Run by the operator",
    text=(
      #|Manage the local or serving Linux machine. Quick commands. Owners run relay ls and relay inspect 41000 to observe intent, kernel targets, legacy managers and pending work. Before handoff stop competing managers yourself. Dockhand never opens a firewall, enables global forwarding, changes the tailnet map or retires another manager.
      #|
      #|Use one root-owned store and a stable installed binary. Start with dockhand relay deploy 41000 --public RELAY_IP --to PUBLIC_IP:PORT --dry-run. Omit --dry-run for a plan. Run confirm with the same credential and store. Replace the target the same way. Remove dependents first with relay uninstall PORT. A changed result includes undo or irreversible when live connections cannot be recovered.
      #|
      #|For reports replace --to with --reporter CREDENTIAL_ID --node SYSTEM_ID. Using that viewer credential run relay report 41000 --to PUBLIC_IP:PORT through serve. Only the same user's unique online endpoint is accepted. For Rex run relay deploy 41001 --public RELAY_IP --system 41000 --node REX_ID. A timer runs relay sync on boot and every 20 seconds. Missing or ambiguous evidence withdraws a followed target. Report and sync act under deployment approval.
      #|
      #|Use relay deploy derp --public RELAY_IP --access verified --pin HEX for TLS on TCP 8443 and STUN on UDP 3478. Public access permits anyone to relay. Inspect derp before advertising. Set --bind to the local address behind NAT. Install /usr/local/bin/derper and give the system manager access to optokens service dockhand-derp-HEX. Its CERT, KEY and CONFIG fields hold base64 of the PEM certificate, PEM private key and private derper JSON respectively. Retain the previous service for rollback. Verified access needs a running local tailscaled with matching client visibility.
      #|
      #|Use nft, conntrack, ss, sysctl, ip and systemctl with IPv4 forwarding already enabled for UDP. For DERP use openssl, curl, Bash and base64. Run relay ls for entries with intent and observed state, other_dnat_ports, other_targets and legacy unit status. Missing or foreign means review ownership. Waiting means no accepted target. Inspect derp checks the local TLS pin, STUN listener, profile and distributed map. A matched map alone cannot prove payload. Keep default regions and validate both directions with UDP unavailable in isolation. Use network replay for captured payload evidence.
      #|
      #|Write previews give relay, id, changed, revision, before and after. Reports omit other listeners. Without --dry-run a deployment or uninstall returns plan_id, plan_expires and confirm when needed. Retry pending work with relay sync. For a new DERP certificate review another deploy using its new pin. To change listener identity uninstall and redeploy.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Relay operation.",
        values=@core.relay_verbs.iter().collect(),
      ),
      @help.Arg::positional(
        "id",
        required=false,
        help="UDP listener 1024 through 65535 or derp.",
      ),
      @help.Arg::option("public", help="Relay public IPv4 address."),
      @help.Arg::option(
        "bind",
        help="Local listener IPv4 behind NAT. Defaults to --public.",
      ),
      @help.Arg::option("to", help="Remote public IPv4 and port."),
      @help.Arg::option(
        "reporter",
        help="Live viewer credential ID from operator list.",
      ),
      @help.Arg::option("node", help="Tailscale stable node ID."),
      @help.Arg::option("system", help="System listener for the same machine."),
      @help.Arg::option(
        "access",
        help="DERP client policy, verified or public.",
      ),
      @help.Arg::option("pin", help="Lowercase certificate SHA256 in hex."),
      @help.Arg::option("confirm", help="Deployment or removal plan ID."),
      @help.Arg::flag("dry-run", help="Preview without applying or recording."),
    ],
  )
}
