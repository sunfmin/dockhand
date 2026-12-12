///|
priv struct Relays {
  site : @core.RelaySite?
  revision : Int64
  entries : Array[@core.Route]
  pending : String
}

///|
fn relays(tx : @db.Tx) -> Relays raise {
  guard tx.query("SELECT revision,entries,pending,site FROM relay", []) is [r] else {
    fail("missing relay intent")
  }
  {
    site: if r.text(3) == "" {
      None
    } else {
      Some(@json.from_json(@json.parse(r.text(3))))
    },
    revision: r.int64(0),
    entries: @json.from_json(@json.parse(r.text(1))),
    pending: r.text(2),
  }
}

///|
fn relay_error(reason : String) -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    reason,
    "Run dockhand relay ls as root on Linux. Check ownership, ports, systemd, forwarding and relay --help. Use relay sync for pending work.",
  )
}

///|
fn viewers(tx : @db.Tx) -> Array[String] raise {
  @operators.live(tx).filter(c => c.role == "viewer").map(c => c.id)
}

///|
async fn legacy() -> Map[String, Json] {
  let info : Map[String, Json] = Map([])
  for name in ["ts-relay.service", "ts-rex-relay.timer", "ts-derper.service"] {
    info[name] = Json::string(
      try {
        let state = unit_state(name)
        if state.contains("UnitFileState=enabled") {
          "enabled"
        } else if state.contains("ActiveState=inactive") {
          "inactive"
        } else {
          "busy"
        }
      } catch {
        _ => "unknown"
      },
    )
  }
  info
}

///|
async fn relay_inventory(
  state : Relays,
  verb : String,
  id : String,
  path : String,
) -> @core.Answer {
  let manager = try {
    let expected = units(
      state.entries,
      @fs.realpath(path),
      @fs.realpath("/proc/self/exe"),
    )
    if expected.is_empty() {
      "unmanaged"
    } else if unit_changes(expected, expected, false).is_empty() {
      "matched"
    } else {
      "drift"
    }
  } catch {
    _ => "unverified"
  }
  let rules = ruleset() catch { _ => "unknown" }
  let entries : Array[Json] = []
  for r in state.entries {
    if id != "" && r.id != id {
      continue
    }
    let observed = if r.id == "derp" {
      if serving_derp(r) {
        "tls_and_stun"
      } else {
        "unverified"
      }
    } else if rules == "unknown" {
      "unknown"
    } else {
      let got = table(rules, r.id)
      if got == "" {
        if r.to == "" {
          "waiting"
        } else {
          "missing"
        }
      } else if got == normalized(r.rules()) {
        "matched"
      } else {
        "foreign"
      }
    }
    let entry : Map[String, Json] = {
      "intent": ToJson::to_json(r),
      "observed": Json::string(observed),
    }
    if r.id == "derp" {
      let map = @json.parse(checked("tailscale", ["debug", "derp-map"])) catch {
        _ => Json::null()
      }
      entry["map"] = Json::string(@core.derp_map(r, map))
      entry["cert_name"] = Json::string("sha256-raw:" + r.pin)
      entry["profile"] = Json::string(
        try {
          derp_check(r)
          "ready"
        } catch {
          _ => "unverified"
        },
      )
    }
    entries.push(Json::object(entry))
  }
  let foreign = []
  let targets : Map[String, Json] = Map([])
  for line in rules.split("\n") {
    if line.split("udp dport ").collect() is [_, tail] &&
      tail.split(" ").collect() is [port, ..] &&
      line.contains("dnat") &&
      !state.entries.any(r => r.id == port.to_owned()) &&
      (id == "" || port == id[:]) {
      foreign.push(port.to_owned())
      if line.split("dnat to ").collect() is [_, dest] &&
        @core.endpoint(dest.trim().to_owned()) is Some(_) {
        targets[port.to_owned()] = Json::string(dest.trim().to_owned())
      }
    }
  }
  report({
    "relay": Json::string(verb),
    "entries": Json::array(entries),
    "manager": Json::string(manager),
    "legacy": Json::object(legacy()),
    "other_targets": Json::object(targets),
    "other_dnat_ports": ToJson::to_json(foreign),
    "kernel": if rules == "unknown" {
      "unknown"
    } else {
      "observed"
    },
    "pending": Json::boolean(state.pending != ""),
    "revision": ToJson::to_json(state.revision),
  })
}

///|
priv struct Transition {
  before : Array[@core.Route]
  after : Array[@core.Route]
  db : String
  exe : String
  derp : Bool
  reporting : Bool
}

///|
priv struct Work {
  changes : Array[UnitChange]
  batch : Batch
}

///|
async fn Transition::plan(t : Transition, retry : Bool) -> Work {
  let old = units(t.before, t.db, t.exe)
  let next = units(t.after, t.db, t.exe)
  let changes = unit_changes(old, next, retry)
  if t.reporting && !changes.is_empty() {
    fail("owner repair required")
  }
  if t.derp {
    if t.after is [d] {
      derp_check(d)
      if t.before.is_empty() &&
        !retry &&
        (occupied("u", "3478") || occupied("t", "8443")) {
        fail("busy")
      }
      if changes.is_empty() && !serving_derp(d) {
        changes.push({ name: DERP_UNIT, data: next[DERP_UNIT], })
      }
    }
    return { changes, batch: { script: "", stale: [], }, }
  }
  if !t.after.is_empty() {
    guard checked("sysctl", ["-n", "net.ipv4.ip_forward"]) == "1" &&
      executable("conntrack") is Some(_) else {
      fail("forwarding")
    }
  }
  { changes, batch: batch(t.before, t.after, ruleset(), retry, t.reporting), }
}

///|
async fn Transition::apply(t : Transition, w : Work) -> Unit {
  apply_units(w.changes)
  nft(w.batch.script, false)
  for r in w.batch.stale {
    forget(r)
  }
  if t.derp && t.after is [d] {
    for i = 0; i < 20; i = i + 1 {
      if serving_derp(d) {
        break
      }
      @async.sleep(100)
    }
  }
  if !t.derp && t.before.length() > t.after.length() {
    let rules = ruleset()
    for row in t.before {
      if !t.after.any(x => x.id == row.id) && table(rules, row.id) != "" {
        fail("removal")
      }
    }
  }
  let verify = { ..t, before: t.after, }.plan(false)
  guard verify.changes.is_empty() && verify.batch.script == "" else {
    fail("verification")
  }
}

///|
async fn Transition::rollback(t : Transition) -> Bool {
  let back = { ..t, before: t.after, after: t.before, }
  try {
    back.apply(back.plan(true))
    true
  } catch {
    _ => false
  }
}

///|
async fn relay(
  store : @db.Store,
  caller : @core.Caller,
  path : String,
  verb : String,
  r : @core.Route,
  confirm : String?,
  dry : Bool,
) -> @core.Answer {
  if verb is ("ls" | "inspect") {
    return relay_inventory(store.read(relays), verb, r.id, path)
  }
  let db = @fs.realpath(path)
  let exe = @fs.realpath("/proc/self/exe") catch { _ => "" }
  if uid() != 0 ||
    ![db, exe].all(p => {
      p.has_prefix("/") &&
      p
      .iter()
      .all(c => {
        c
        is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '/' | '_' | '.' | '-' | '+')
      })
    }) {
    return relay_error(
      "Relay writes require Linux root and safe absolute paths.",
    )
  }
  let lock = if !dry && (confirm is Some(_) || verb is ("sync" | "report")) {
    let f = @fs.open(
      "/run/dockhand-relay.lock",
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=0o600,
    )
    f.lock(Exclusive)
    Some(f)
  } else {
    None
  }
  defer (if lock is Some(f) { f.close() })
  let host_lock = site_lock(db, lock is Some(_))
  defer (if host_lock is Some(file) { file.close() })
  let state = store.read(relays)
  let before = state.entries
  let live = store.read(viewers)
  if verb == "report" {
    guard caller is Operator(credential~, role=Viewer, ..) &&
      before.any(x => x.reporter == credential && x.id == r.id) &&
      live.contains(credential) else {
      return denied(RoleNeeded, Relay(verb~, route=r, confirm~, dry_run=dry))
    }
  }
  let recovering = state.pending != ""
  if recovering && verb != "sync" {
    return relay_error("An interrupted operation needs relay sync.")
  }
  let prev : Array[@core.Route] = if recovering {
    @json.from_json(@json.parse(state.pending[1:].to_owned()))
  } else {
    before
  }
  let derp = r.id == "derp" || state.pending.has_prefix("d")
  let ips = local_addresses() catch {
    _ => return relay_error("Cannot read local addresses.")
  }
  let view = if !derp && (r.node != "" || before.any(x => x.node != "")) {
    @json.parse(checked("tailscale", ["debug", "netmap"])) catch {
      _ => Json::null()
    }
  } else {
    Json::null()
  }
  let after = if recovering {
    before
  } else {
    match @core.routes(before, verb, r, view, live, ips) {
      Err(why) => return @core.Answer::usage(why)
      Ok(next) => next
    }
  }
  fn selected(items : Array[@core.Route]) {
    items.filter(x => (x.id == "derp") == derp)
  }
  let t : Transition = {
    before: selected(prev),
    after: selected(after),
    db,
    exe,
    derp,
    reporting: verb == "report",
  }
  if t.after.any(x => !ips.contains(x.listen())) {
    return relay_error("Bind to a current local IPv4 address.")
  }
  if !recovering && verb != "uninstall" && !t.after.is_empty() {
    let managers = legacy()
    let names = if derp {
      ["ts-derper.service"]
    } else {
      ["ts-relay.service", "ts-rex-relay.timer"]
    }
    if names.any(name => managers.get(name) != Some("inactive")) {
      return relay_error("Check legacy managers and complete handoff first.")
    }
  }
  let w = t.plan(recovering) catch {
    _ =>
      return relay_error(
        "Cannot verify listener, credentials, rules or manager ownership.",
      )
  }
  let changed = recovering ||
    before != after ||
    !w.changes.is_empty() ||
    w.batch.script != ""
  let request = @core.Request::Relay(
    verb~,
    route=r,
    confirm=None,
    dry_run=false,
  )
  let effect : Json = {
    "relay": Json::string(verb),
    "id": Json::string(r.id),
    "changed": Json::boolean(changed),
    "revision": ToJson::to_json(state.revision),
    "before": ToJson::to_json(t.before),
    "after": ToJson::to_json(t.after),
    "undo": Json::null(),
    "irreversible": "Live UDP translations and sessions cannot be restored. Review a new deployment to revert intent.",
  }
  let response = if verb == "report" {
    report({
      "relay": "report",
      "id": Json::string(r.id),
      "changed": Json::boolean(changed),
      "undo": Json::null(),
      "irreversible": "Old flows cannot be restored.",
    })
  } else {
    report(effect)
  }
  let answer = reviewed(
    store,
    caller,
    request,
    confirm,
    r.line(verb),
    tx => {
      if relays(tx).revision != state.revision {
        return "changed"
      }
      effect.stringify()
    },
    tx => {
      if viewers(tx) != live || relays(tx).revision != state.revision {
        return relay_error("Authorization or revision changed.")
      }
      if changed && !recovering {
        tx.execute("UPDATE relay SET pending=?,revision=revision+1", [
          Text(
            (if derp { "d" } else { "u" }) + ToJson::to_json(after).stringify(),
          ),
        ])
      }
      if changed || verb != "sync" {
        record(tx, caller, request, {
          "relay": Json::string(verb),
          "object": Json::string(r.id),
          "verification": if changed {
            "reserved"
          } else {
            "unchanged"
          },
        })
      }
      response
    },
    dry_run=dry,
    direct=!changed || verb is ("report" | "sync"),
  )
  if dry || !changed || !(answer is Report(..)) {
    return answer
  }
  let result = try {
    t.apply(w)
    "verified"
  } catch {
    _ => if !recovering && t.rollback() { "rolled_back" } else { "pending" }
  }
  store.write(dry_run=false, tx => {
    if result != "pending" {
      let final_entries = if result == "verified" { after } else { before }
      tx.execute("UPDATE relay SET entries=?,pending='',revision=revision+1", [
        Text(ToJson::to_json(final_entries).stringify()),
      ])
    }
    let evidence : Json = {
      "relay": Json::string(verb),
      "object": Json::string(r.id),
      "verification": Json::string(result),
    }
    tx.change(kind="relay", id=r.id, from=None, to=Some(evidence))
    record(tx, caller, request, evidence)
  })
  |> ignore
  if result == "verified" {
    answer
  } else {
    relay_error("Relay transition failed (" + result + ").")
  }
}
