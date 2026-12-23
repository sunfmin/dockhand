///|
#derive(Eq)
priv struct Reservation {
  base : Int32
  guid : String
  home_id : String
  state : String
  pending : String
  revision : Int64
  batch : String
  checksum : String
  phase : String
}

///|
fn reservation(
  tx : @db.Tx,
  name : String,
  add~ : Bool = false,
  port_base~ : Int32? = None,
) -> Reservation? raise {
  if tx.query(
      "SELECT base,guid,home_id,state,pending,revision,batch,checksum,phase FROM accounts WHERE name=?",
      [Text(name)],
    )
    is [r] {
    let base = r.int(0)
    guard @core.valid_base(base) && port_base.unwrap_or(base) == base else {
      return None
    }
    return Some({
      base,
      guid: r.text(1),
      home_id: r.text(2),
      state: r.text(3),
      pending: r.text(4),
      revision: r.int64(5),
      batch: r.text(6),
      checksum: r.text(7),
      phase: r.text(8),
    })
  }
  guard add else { return None }
  let used = tx.query("SELECT base FROM accounts", []).map(row => row.int(0))
  let mut base = port_base.unwrap_or(30000)
  while port_base is None && used.contains(base) {
    base += 100
  }
  guard @core.valid_base(base) && !used.contains(base) else { return None }
  Some({
    base,
    guid: "",
    home_id: "",
    state: "absent",
    pending: "",
    revision: 0L,
    batch: "",
    checksum: "",
    phase: "",
  })
}

///|
fn account_error(reason : String) -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    reason,
    "Run dockhand user inspect NAME as owner on a Mac with a protected root store. Check identity, sudo policy, port range and Rex. Drain work, suspend before removal and review any pending verb again.",
  )
}

///|
fn Reservation::uid(r : Reservation) -> Int32 {
  300 + r.base / 100
}

///|
fn Reservation::arguments(
  r : Reservation,
  name : String,
  mode : String,
  extra : Array[String],
) -> Array[String] {
  [
    mode,
    name,
    r.base.to_string(),
    r.guid,
    r.home_id,
    r.state,
    r.pending,
    r.uid().to_string(),
    ..extra,
  ]
}

///|
async fn Reservation::system(
  r : Reservation,
  name : String,
  mode : String,
  extra~ : Array[String] = [],
) -> String {
  mac_probe(
    account_script,
    r.arguments(name, mode, extra),
    // Even the read-only activation pass runs directory, port and Rex
    // checks in sequence. Bound the whole script as for Mac setup.
    timeout_ms=if mode == "dev" { 1200000 } else { SETUP_MS },
  ).unwrap_or("unknown")
}

///|
/// Serialize account transitions with confirmed development changes.
async fn users_lock(db : String, confirm : String?) -> @fs.File? {
  if confirm is Some(_) {
    let f = @fs.open(
      @fs.realpath(db) + ".users.lock",
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=0o600,
    )
    f.lock(Exclusive)
    Some(f)
  } else {
    None
  }
}

///|
async fn account(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  c : @core.AccountCommand,
  migration~ : @core.Migration? = None,
) -> @core.Answer {
  let lock = users_lock(db, c.confirm)
  defer (if lock is Some(f) { f.close() })
  fn requested(tx : @db.Tx) -> Reservation? raise {
    let result = reservation(
      tx,
      c.name,
      add=c.verb == "add",
      port_base=c.port_base,
    )
    if migration is Some({ verb: "prepare", .. }) &&
      result is Some({ guid: "", .. }) &&
      !@operators.live(tx, operator=c.name).is_empty() {
      return None
    }
    result
  }
  let (prior, cursor) = store.read(tx => (requested(tx), tx.cursor()))
  guard prior is Some(r) else {
    return account_error(
      "Unknown account or conflicting UID and port reservation.",
    )
  }
  if migration is Some(m) {
    let fresh = r.guid == "" && m.verb == "prepare"
    if !fresh &&
      (r.batch != m.batch || (m.verb == "prepare" && r.checksum != m.sha256)) {
      return account_error("Name reserved for another account or transfer.")
    }
  }
  let transition = c.target(r.state, r.pending)
  let activating = transition == Some("active") && r.state != "active"
  let work = r.system(c.name, if activating { "activate" } else { "probe" })
  if work == "no-rex" {
    return @core.Answer::refuse(
      JobFailed,
      "No trusted Rex executable is available to the standard account.",
      "Install the signed Rex Server bundle under /usr/local/libexec and link /usr/local/bin/rex directly to its Contents/MacOS/rex with an absolute path. Use root ownership, mode 755 and no ACLs on the executable and directories. Retry the dry run and review again.",
    )
  }
  guard work is ("idle" | "busy") else {
    return account_error(
      "Cannot verify the Mac identity, private home, privileges, ports or work.",
    )
  }
  let home = "/Users/" + c.name
  let fields : Map[String, Json] = {
    "user": Json::string(c.verb),
    "name": Json::string(c.name),
    "uid": ToJson::to_json(r.uid()),
    "home": Json::string(home),
    "port_base": ToJson::to_json(r.base),
    "port_end": ToJson::to_json(r.base + 99),
    "rex_socket": Json::string(
      home + "/Library/Application Support/rex/server.sock",
    ),
    "state": Json::string(r.state),
    "pending": Json::string(r.pending),
    "revision": ToJson::to_json(r.revision),
    "busy": Json::boolean(work == "busy"),
    "identity": Json::string(r.guid),
    "home_id": Json::string(r.home_id),
  }
  if r.batch != "" {
    fields["batch"] = Json::string(r.batch)
    fields["phase"] = Json::string(r.phase)
  }
  if c.verb == "inspect" {
    fields["cursor"] = Json::string(cursor)
    return report(Json::object(fields))
  }
  guard transition is Some(target) else {
    return account_error(
      "Invalid transition. Complete pending changes and suspend before removal.",
    )
  }
  let changed = target != r.state
  if changed && work == "busy" && target != "active" {
    return account_error("Active work blocks suspension and removal.")
  }
  fields["changed"] = Json::boolean(changed)
  fields["target"] = Json::string(target)
  if changed {
    c.recovery(fields)
    if c.verb == "suspend" && r.phase == "switched" {
      fields["undo"] = [
        Json::string("dockhand user resume " + c.name),
        Json::string(
          "dockhand migrate switch " + c.name + " --batch " + r.batch,
        ),
      ]
    }
  }
  let (request, line) = match migration {
    Some(m) => {
      fields["migrate"] = Json::string(m.verb)
      fields["batch"] = Json::string(m.batch)
      if m.verb == "prepare" {
        fields["sha256"] = Json::string(m.sha256)
      }
      (@core.Request::Migrate({ ..m, confirm: None, }), m.line())
    }
    None => (@core.Request::Account({ ..c, confirm: None, }), c.line())
  }
  let effect = Json::object(fields)
  if c.dry_run {
    return report(effect)
  }
  let mut next = { ..r, pending: c.verb, revision: r.revision + 1L, }
  if r.guid == "" && c.confirm is Some(_) {
    guard mac_probe("uuidgen", []) is Some(guid) else {
      return account_error("Could not allocate an identity.")
    }
    next = { ..next, guid, }
    if migration is Some(m) {
      next = { ..next, batch: m.batch, checksum: m.sha256, phase: "prepared", }
    }
  }
  let answer = reviewed(
    store,
    caller,
    request,
    c.confirm,
    line,
    tx => {
      if requested(tx) == prior {
        effect.stringify()
      } else {
        "reservation changed"
      }
    },
    tx => {
      if changed {
        tx.execute(
          "INSERT INTO accounts(name,base,guid,pending,revision,batch,checksum,phase) VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(name) DO UPDATE SET pending=excluded.pending,revision=excluded.revision",
          [
            Text(c.name),
            Int64(r.base.to_int64()),
            Text(next.guid),
            Text(c.verb),
            Int64(next.revision),
            Text(next.batch),
            Text(next.checksum),
            Text(next.phase),
          ],
        )
        tx.change(
          kind="account_plan",
          id=c.name,
          from=None,
          to=Some(Json::string(c.verb)),
        )
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run=false,
    direct=!changed,
  )
  guard changed && answer is Report(..) && c.confirm is Some(_) else {
    return answer
  }
  // Bind the staged inode before it can be moved into the login path.
  if next.home_id == "" {
    let home_id = next.system(c.name, "stage")
    guard home_id.contains(":") &&
      home_id.iter().all(ch => ch is ('0'..<='9' | ':')) else {
      return account_error("Could not stage a new private home.")
    }
    store.write(dry_run=false, tx => {
      tx.execute("UPDATE accounts SET home_id=? WHERE name=?", [
        Text(home_id),
        Text(c.name),
      ])
      tx.change(
        kind="account_home",
        id=c.name,
        from=None,
        to=Some(Json::string(home_id)),
      )
    })
    |> ignore
    next = { ..next, home_id, }
  }
  let after = {
    ..next,
    state: target,
    phase: if target == "suspended" && next.phase == "switched" {
      "imported"
    } else {
      next.phase
    },
    pending: "",
    revision: next.revision + 1L,
  }
  let observed = if next.system(c.name, "apply") == "applied" {
    after.system(c.name, "probe")
  } else {
    "unknown"
  }
  guard observed == "idle" || (target == "active" && observed == "busy") else {
    return account_error(
      "Incomplete account change. The reservation and home are protected.",
    )
  }
  store.write(dry_run=false, tx => {
    tx.execute(
      "UPDATE accounts SET state=?,phase=?,pending='',revision=revision+1 WHERE name=?",
      [Text(target), Text(after.phase), Text(c.name)],
    )
    guard requested(tx) == Some(after) else { fail("account changed") }
    tx.change(
      kind="account",
      id=c.name,
      from=Some(Json::string(r.state)),
      to=Some(Json::string(target)),
    )
    if after.batch != "" {
      fields["phase"] = Json::string(after.phase)
    }
    fields["before"] = Json::string(r.state)
    fields["state"] = Json::string(after.state)
    fields["pending"] = ""
    fields["revision"] = ToJson::to_json(after.revision)
    fields["busy"] = Json::boolean(observed == "busy")
    fields["identity"] = Json::string(after.guid)
    fields["home_id"] = Json::string(after.home_id)
    record(tx, caller, request, effect)
  })
  |> ignore
  report(effect)
}
