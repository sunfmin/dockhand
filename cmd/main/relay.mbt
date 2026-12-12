///|
fn relay_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "relay",
    group="Run by the operator",
    text=(
      #|Manage the local or serving Linux machine. Quick commands. Owners run relay ls and relay inspect 41000 to observe intent, kernel targets, legacy managers and pending work. Before handoff stop competing managers yourself. This listener command never opens a firewall, enables global forwarding, changes the tailnet map or retires another manager.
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

///|
fn host_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "relay-host",
    group="Run by the operator",
    text=(
      #|Plan and check this Linux relay on the local or serving machine. Quick owner commands. Keep external console access. Never change SSH, DERP, proxies, host firewall, routes or existing managers during onboarding.
      #|
      #|Start with dockhand relay-host init --provider vmiss --public PUBLIC_IP --peer STABLE_ID --dry-run. Use the stable node ID of another personal untagged device from tailscale status --json. For lighthouse add --region REGION --instance INSTANCE. Run without --dry-run for a review and run its confirm command as the same owner on the same store. Only init and retire change local intent. Resume with dockhand relay-host check after each manual step.
      #|
      #|## Prepare
      #|
      #|Check the release checksum and dockhand --version first. Use one stable root-owned binary and store. The init and retire previews show relay_host, changed, before, after, revision, preserved listener IDs, suggested UDP drain_order, next and undo when changed. A review adds plan, plan_id, plan_expires and confirm. Check uses the saved site and returns os, install, missing or failing tools, legacy managers, identity, forwarding, udp (matching local translations), pending recovery, next, resume and cursor. Follow next with the owner, then run resume (dockhand relay-host check) on that same store.
      #|
      #|On Ubuntu or AlmaLinux review the install line with the operator. Configure the official signed Tailscale package repository first. Install only missing packages, check systemctl is-active tailscaled and start a new daemon only with approval. On login_required only the owner should follow next at the console, authenticating as the reference device's user without tags or an auth key. On approval_required review that device in the admin console. On review_preferences or unverified inspect tailscale debug prefs and status privately. Keep DNS, route acceptance, Tailscale SSH, advertised routes, tags and exit nodes off. Do not reset an existing installation. Review forwarding separately, then use relay ls, relay deploy and relay inspect as described by dockhand relay --help. Login alone proves no forwarding.
      #|
      #|## Check capacity and access
      #|
      #|Run dockhand relay-host capacity. For Lighthouse install tccli on PATH and provide TENCENTCLOUD_SECRET_ID and TENCENTCLOUD_SECRET_KEY in optokens service tencentcloud, default account. Use only the needed Lighthouse permissions. Other providers, missing access and unavailable readings give unknown. For example, {"relay_host":"capacity","provider":"vmiss","bandwidth_mbps":"unknown","traffic":"unknown","expires":"unknown","renewal":"unknown","manual":"…","cursor":"1"}. Traffic lists each package's start, end, total_bytes, used_bytes, remaining_bytes and overflow_bytes. Expiry is separate from the package period. Follow manual in the console.
      #|
      #|After deploying a listener, preview dockhand relay-host firewall 41000 --source CLIENT_IP/32 --dry-run. This checks intent offline and labels the proposed rule unchecked. Omit --dry-run to read actual policy. A present rule changes nothing. A conflict needs owner review. For unknown inspect the provider firewall manually, matching instance, address, source and port. If there is no provider firewall review the host policy and test traffic. Never disable a firewall. Only after separate owner authorization for the source and UDP port, confirm a missing rule or add that single allow in the console. Public access requires explicit approval of 0.0.0.0/0. The result gives relay_host, status, changed, instance, region, public, rule, revision, firewall_version and manual when unknown. Exposure is irreversible and undo is null. After a timeout repeat the read before deciding. No command buys, renews or deletes a cloud resource.
      #|
      #|## Replace or retire
      #|
      #|Leave the old relay advertised. On the new machine repeat setup for each old listener using fresh local reporter credentials. Keep system and Rex separate. With approval, test the new path alongside the old one. Run dockhand relay-host replace 41000 --evidence trial.json per port. The caller supplies {"kind":"dockhand.relay-trial","version":1,"listener":"PUBLIC_IP:41000","target":"TARGET_IP:PORT","observations":{…}} using the current relay inspect target. Use the same object for the HTTP evidence field.
      #|
      #|See dockhand help observations. Supply empty hosts and exactly two attributed payload samples from source relay for this candidate, path udp, sides a and b, same positive attempt ID, node, a_port and b_port (target port). Both must span the entire observations window within the past five minutes. Use measured application bytes, never packet counts. The result gives relay_host, port, verified, next and cursor. A failed trial keeps the old path. Withdraw only the candidate advertisement with owner approval and retest the old path.
      #|
      #|Verify DERP payload, pin and map separately. Obtain separate owner approval before any cutover, restart, withdrawal or deletion. Drain old advertisements, repeat transfers and keep the old machine available for rollback. Preview relay-host retire --dry-run on the old machine. For approved cleanup review relay uninstall PORT in drain_order, inspect remaining dependencies and remove only separately authorized cloud rules. Confirm retirement to detach local onboarding intent alone. SSH, proxies, DERP and any remaining listeners stay in place. Check billing and expiry in the provider console.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Host operation.",
        values=@core.host_verbs.iter().collect(),
      ),
      @help.Arg::positional(
        "port",
        required=false,
        help="One managed UDP listener for firewall or replace.",
      ),
      @help.Arg::option("provider", help="lighthouse, vmiss or manual."),
      @help.Arg::option("public", help="Relay public IPv4."),
      @help.Arg::option("peer", help="Personal reference node stable ID."),
      @help.Arg::option("instance", help="Lighthouse instance ID."),
      @help.Arg::option("region", help="Lighthouse region."),
      @help.Arg::option(
        "source",
        help="Explicit authorized public IPv4/32 or 0.0.0.0/0.",
      ),
      @help.Arg::option("evidence", help="Trial file or - from caller."),
      @help.Arg::option("confirm", help="Reviewed plan ID."),
      @help.Arg::flag(
        "dry-run",
        help="Preview without changing intent or contacting the cloud.",
      ),
    ],
  )
}
