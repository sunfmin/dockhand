///|
fn host_error(message : String) -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    message,
    "Run dockhand relay-host --help, relay-host check and relay ls. Preserve the old path and review again.",
  )
}

///|
/// Share the store lock with listener mutations while a confirmed cloud
/// change is in flight. Never hold a SQLite transaction across an API call.
async fn site_lock(db : String, needed : Bool) -> @fs.File? {
  if !needed {
    return None
  }
  let file = @fs.open(
    @fs.realpath(db) + ".relay.lock",
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=0o600,
  )
  file.lock(Exclusive)
  Some(file)
}

///|
async fn relay_host(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  h : @core.HostOp,
) -> @core.Answer {
  let lock = site_lock(db, h.confirm is Some(_))
  defer (if lock is Some(file) { file.close() })
  let (state, cursor) = store.read(tx => (relays(tx), tx.cursor()))
  let site = state.site
  if h.verb is ("init" | "retire") {
    let after = if h.verb == "init" { Some(h.site) } else { None }
    if state.pending != "" {
      return host_error("Run dockhand relay sync before changing intent.")
    }
    let changed = after != site
    let retire = "dockhand relay-host retire"
    let fields : Map[String, Json] = {
      "relay_host": Json::string(h.verb),
      "changed": Json::boolean(changed),
      "before": @core.optional_json(site),
      "after": @core.optional_json(after),
      "revision": ToJson::to_json(state.revision),
      "next": if after is Some(_) {
        "dockhand relay-host check"
      } else {
        "Only detach intent. Keep SSH, DERP and proxies. Verify drain and obtain separate authority before removing any listener or rule."
      },
      "drain_order": ToJson::to_json(
        (state.entries.filter(r => r.system != "") +
        state.entries.filter(r => r.system == "" && r.id != "derp")).map(r => {
          r.id
        }),
      ),
      "preserved": ToJson::to_json(state.entries.map(r => r.id)),
    }
    if changed {
      fields["undo"] = [
        Json::string(site.map(s => s.init_line()).unwrap_or(retire)),
      ]
    }
    return review_host(
      store,
      caller,
      h,
      state.revision,
      after.map(s => s.init_line()).unwrap_or(retire),
      changed,
      Json::object(fields),
      tx => {
        if changed {
          tx.execute("UPDATE relay SET revision=revision+1,site=?", [
            Text(after.map(s => ToJson::to_json(s).stringify()).unwrap_or("")),
          ])
          tx.change(
            kind="relay-host",
            id="local",
            from=site.map(s => Json::string(s.provider)),
            to=after.map(s => Json::string(s.provider)),
          )
        }
        { "changed": Json::boolean(changed) }
      },
    )
  }
  guard site is Some(site) else {
    return host_error("Run dockhand relay-host init first.")
  }
  if h.verb == "check" {
    return report(host_check(state, site, cursor))
  }
  if h.verb == "capacity" {
    return capacity(site, cursor)
  }
  guard state.pending == "" &&
    state.entries
    .iter()
    .find_first(r => {
      r.id == h.port && r.to != "" && r.public_ip == site.public_ip
    })
    is Some(r) else {
    return host_error(
      "Require one active local UDP listener with this public address.",
    )
  }
  if !h.dry_run {
    let checks = host_check(state, site, cursor)
    guard checks
      is {
        "os": "ubuntu"
        | "almalinux",
        "missing": [],
        "udp": Array(ports),
        "forwarding": True,
        "identity": "verified",
        "legacy": {
          "ts-relay.service": "inactive",
          "ts-rex-relay.timer": "inactive",
          ..
        },
        ..
      } &&
      ports.contains(Json::string(r.id)) else {
      return host_error(
        "Cannot verify installation, identity or live UDP translation.",
      )
    }
  }
  if h.verb == "firewall" {
    return firewall(store, caller, h, site, r, state.revision)
  }
  guard h.evidence is Some(input) &&
    @network.trial(r, input, @env.now().to_double()) &&
    store.read(relays).revision == state.revision else {
    return host_error(
      "No matching recent two-way trial. Keep the old listener advertised.",
    )
  }
  report({
    "relay_host": "replace",
    "port": Json::string(r.id),
    "verified": true,
    "cursor": Json::string(cursor),
    "next": "Keep both paths. Repeat for every system and Rex port and verify DERP separately before requesting cutover.",
  })
}

///|
async fn observation(tool : String, args : Array[String]) -> String {
  checked(tool, args) catch {
    _ => ""
  }
}

///|
async fn host_check(
  state : Relays,
  site : @core.RelaySite,
  cursor : String,
) -> Json {
  let release = observation("cat", ["/etc/os-release"])
  let os = release
    .split("\n")
    .find_first(line => line.has_prefix("ID="))
    .map(line => line[3:].to_owned().replace_all(old="\"", new=""))
    .unwrap_or("")
  let install = match os {
    "ubuntu" => "apt-get install nftables conntrack iproute2 procps tailscale"
    "almalinux" =>
      "dnf install nftables conntrack-tools iproute procps-ng tailscale"
    _ => "Check /etc/os-release. Review equivalent packages manually."
  }
  let missing = []
  let addresses = local_addresses() catch {
    _ => {
      missing.push("ip")
      []
    }
  }
  let rules = ruleset() catch {
    _ => {
      missing.push("nft")
      ""
    }
  }
  for
    (tool, args) in [
      ("conntrack", ["-V"]),
      ("ss", ["-Hanu"]),
      ("tailscale", ["version"]),
      ("systemctl", ["is-active", "tailscaled"]),
    ] {
    if (try {
        let value = checked(tool, args)
        tool != "ss" && value == ""
      } catch {
        _ => true
      }) {
      missing.push(tool)
    }
  }
  let forwarding = observation("sysctl", ["-n", "net.ipv4.ip_forward"]) == "1"
  let identity = site.identity(
    @json.parse(observation("tailscale", ["status", "--json"])) catch {
      _ => Json::null()
    },
    @json.parse(observation("tailscale", ["debug", "prefs"])) catch {
      _ => Json::null()
    },
  )
  let udp = []
  for r in state.entries {
    if r.id != "derp" &&
      addresses.contains(r.listen()) &&
      r.public_ip == site.public_ip &&
      r.to != "" &&
      table(rules, r.id) == normalized(r.rules()) &&
      !other_dnat(rules, r.id, normalized(r.rules())) &&
      !(occupied("u", r.id) catch { _ => true }) {
      udp.push(r.id)
    }
  }
  let next : String = if !missing.is_empty() ||
    !(os is ("ubuntu" | "almalinux")) {
    "Review packages and tailscaled service. Recheck with dockhand relay-host check as root."
  } else if identity == "login_required" {
    "Owner only on fresh setup: tailscale up --accept-dns=false --accept-routes=false --ssh=false. Sign in personally without tags, then rerun dockhand relay-host check."
  } else if identity != "verified" {
    "Owner must review device approval, user, peer, tags, DNS, SSH and routes. Preserve any existing service."
  } else if !forwarding {
    "Review sysctl net.ipv4.ip_forward and forwarding policy separately with the owner."
  } else if state.pending != "" || udp.is_empty() {
    "Inspect dockhand relay ls and review pending work or deploy one listener."
  } else {
    "Check cloud policy and verify real transfers both ways. Local rules alone cannot prove payload."
  }
  {
    "relay_host": "check",
    "resume": "dockhand relay-host check",
    "site": ToJson::to_json(site),
    "os": Json::string(os),
    "install": Json::string(install),
    "missing": ToJson::to_json(missing),
    "identity": Json::string(identity),
    "forwarding": Json::boolean(forwarding),
    "udp": ToJson::to_json(udp),
    "pending": Json::boolean(state.pending != ""),
    "next": Json::string(next),
    "legacy": Json::object(legacy()),
    "cursor": Json::string(cursor),
  }
}

///|
fn review_host(
  store : @db.Store,
  caller : @core.Caller,
  h : @core.HostOp,
  revision : Int64,
  line : String,
  changed : Bool,
  effect : Json,
  apply : (@db.Tx) -> Json raise,
) -> @core.Answer raise {
  let request = @core.Request::RelayHost({ ..h, confirm: None, dry_run: false, })
  reviewed(
    store,
    caller,
    request,
    h.confirm,
    line,
    tx => {
      if relays(tx).revision == revision {
        effect.stringify()
      } else {
        "changed"
      }
    },
    tx => {
      if relays(tx).revision != revision {
        return host_error("Relay changed. Review again.")
      }
      record(tx, caller, request, apply(tx))
      report(effect)
    },
    dry_run=h.dry_run,
    direct=!changed,
  )
}
