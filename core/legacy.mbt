///|
/// The checklist travels with the binary. A local observation cannot
/// certify a deployment, a remote workload or the removal of a script.
pub fn replacements(version : String) -> Json {
  let rows : Array[Json] = []
  fn item(
    source : String,
    duty : String,
    command : String,
    needs : String,
    verify : String,
    gap : String,
    rollback : String,
  ) {
    rows.push({
      "source": Json::string(source),
      "duty": Json::string(duty),
      "command": Json::string(command),
      "requires": Json::string(needs),
      "verify": Json::string(verify),
      "gap": Json::string(gap),
      "rollback": Json::string(rollback),
      "dockhand": Json::string(version),
      "legacy_version": Json::null(),
      "acceptance": if command == "" {
        "excluded"
      } else {
        "pending"
      },
      "retire": false,
    })
  }
  let machine = "hexnode/00-machine-setup.sh"
  let ts = "hexnode/20-tailscale.sh"
  let root = "ssh/root/10-machine.sh"
  let add = "ssh/root/30-add-user.sh"
  let report = "ssh/root/50-report.sh"
  let lease = "Inspect disabled after release, wait for expiry, then restore the saved job."
  item(
    machine, "power and recovery", "mac bootstrap", "Hexnode and root", "mac check after a cold boot",
    "hardware support varies", "restore prior power settings at console",
  )
  item(
    machine, "screen sharing", "mac check", "authorized desktop", "view and control from another device",
    "enablement and consent are manual", "restore Sharing policy",
  )
  item(
    ts, "daemon install and update", "mac apply", "verified staged daemon", "boot and check live signature and firewall",
    "no fetch, replacement or persistent firewall repair", "restore approved daemon and profile",
  )
  item(
    ts, "join and SSH", "mac check", "console login and reviewed ACLs", "new remote login with expected identity",
    "no key or tag provisioning", "use console and previous ACLs",
  )
  item(
    ts, "system UDP renewal", "mapping import", "tailscale job and single mapping",
    "inspect lease and two-way payload", "independent writers require manual exclusion",
    lease,
  )
  item(
    ts, "relay report and advertisements", "network plan", "relay report credential and ordered entries",
    "inspect and replay both ways", "caller publishes and activates", "restore ordered entries",
  )
  item(
    ts, "preferred DERP", "network diagnose", "approved distributed map", "check fallback with UDP blocked in isolation",
    "no forced preference watchdog", "keep previous region",
  )
  item(
    root, "firewall, stealth, updates and remote login", "mac check", "MDM and console",
    "review policy and open a fresh SSH session", "native SSH and global policy remain external",
    "restore MDM policy",
  )
  item(
    root, "Rosetta, CLT and Xcode license", "dev catalog", "approved system toolchain",
    "build a sample as the holder", "system prerequisites outside tool pins", "keep platform installer",
  )
  item(
    root, "desktop defaults, Spotlight, diagnostics, Bluetooth and Time Machine",
    "report", "desktop policy owner", "inspect policy and new login", "no quiet-session or OS defaults management",
    "retain desktop policy",
  )
  item(
    root, "memory guard", "report", "resource visibility", "compare pressure and incidents",
    "no process killing", "retain existing guard",
  )
  item(
    root, "boot user agents", "service status", "GUI session", "verify after login",
    "no shared boot loader replacement", "preserve unrelated agents",
  )
  item(
    "ssh/root/20-hexnode-profile.sh", "Full Disk Access", "mac profile", "running signed daemon and MDM",
    "mac check after signature change", "upload and other grants manual", "reapply previous matched pair",
  )
  item(
    add, "account, groups, home and ports", "user add", "protected root store and free block",
    "user inspect and independent login", "no adoption, admin, password reset or screen grant",
    "suspend new account",
  )
  item(
    add, "shell, git identity and development tools", "dev apply", "active standard account and approved archives",
    "dev inspect and build", "no identity, skill or personal login transfer", "restore previous selection",
  )
  item(
    add, "personal proxy and agent setup", "dev inspect", "holder consent and proxy service",
    "verify tool login and egress", "no subscription, Claude installer or Orca setup",
    "retain holder configuration",
  )
  item(
    "ssh/root/40-remove-user.sh", "offboarding", "user suspend", "idle managed account",
    "check denied login and retained files", "remove keeps home, no forced drain",
    "resume before removal",
  )
  item(
    "ssh/root/45-move-home.sh", "home move", "migrate import", "reviewed export, optokens and fresh destination",
    "compare, verify and test after switch", "no APFS relocation, ACLs or extended attributes",
    "route to source and withdraw destination",
  )
  item(
    report, "access, users, tools and resources", "report", "owner and collector access",
    "compare permissions and active sessions", "no legacy log ingestion", "retain original report",
  )
  item(
    report, "path and incident history", "network history", "scheduler samples",
    "compare events and gaps with incidents", "no backfill", "retain prior evidence",
  )
  item(
    report, "change audit", "db export", "private owner session", "match audit outcomes to changes",
    "no external action trail", "retain independent audit",
  )
  item(
    "local SQLite", "enrollment recovery", "restore", "backup, verify, optokens and verified local node",
    "inspect restored duties and unchanged grants", "no home, lease, grant or history restore",
    "restore prior verified backup",
  )
  item(
    "relay/10-udp-forward.sh", "system forwarding and reports", "relay deploy", "Linux forwarding, nft and dedicated port",
    "inspect target, counters and inbound trial", "no SSH updater or global forwarding changes",
    "withdraw new advertisement before uninstall",
  )
  item(
    "relay/15-rex-forward.sh", "Rex target tracking", "relay sync", "system listener and embedded peer",
    "exercise target change and loss", "stop old timer separately", "remove dependent first and restore timer",
  )
  item(
    "relay/20-derper.sh", "DERP, TLS and STUN", "relay inspect", "derper, pinned certificate and optokens",
    "verify distributed map and fallback payload", "external certificate and map approval",
    "restore old map before draining",
  )
  item(
    "mac-host/scripts/where-is-the-user.sh", "console, clipboard and Rex display",
    "here status", "acting holder, foreground console or verified Rex app ID", "test another console, a disconnect and a localhost page on the intended client",
    "requires holder confirmation of the device and rendering", "close the view and stop the preview server, use reply text",
  )
  item(
    "mac-host/scripts/homebrew.sh", "private packages, mirrors, PATH and upgrades",
    "tools path", "approved pins and private prefix backup", "check executable path, cached retry, bottle refusal and app launch",
    "manager traffic unmetered and Mac packages need independent checks", "reapply prior pins and restore the prefix and apps while idle",
  )
  item(
    "mac-host/scripts/ssh-back.sh", "authorized return SSH", "back setup", "personal Mac login and approved batch SSH to the peer",
    "check back status, the peer alias, host pin and reconnect after login", "two-Mac login and forwarding checks pending",
    "back remove PEER --apply while idle, repeat when the peer is reachable",
  )
  item(
    "mac-host/scripts/mihomo.sh", "personal proxy", "proxy legacy", "holder reviews proxy takeover --dry-run and approved mihomo pin",
    "proxy check, authenticated downloads and bypass paths", "isolated Mac acceptance pending, keep old script and files",
    "holder runs proxy rollback or proxy recover after interruption",
  )
  item(
    "per-user/rex-udp-relay", "Rex UDP renewal", "mapping import", "managed Rex and single mapping",
    "inspect lease, pairing and payload both ways", "repeat in each account", lease,
  )
  item(
    "local Rex", "server lifecycle", "rex install", "holder and idle verified instance",
    "inspect socket, sessions, login and pairing", "manual reauthorization", "follow rex repair guidance",
  )
  for
    (source, duty) in [
      ("ssh/root/35-orca-server.sh", "Orca"),
      ("mac-host/scripts/orca-server.sh", "Orca"),
    ] {
    item(
      source, duty, "", "separate owner", "confirm unaffected", "outside scope",
      "leave untouched",
    )
  }
  Json::array(rows)
}
