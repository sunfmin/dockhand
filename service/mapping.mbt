///|
priv struct Lease {
  port : Int32
  tag : String
  revision : Int64
  due : Int64
  failures : Int32
  imported : Json
  last : Json
}

///|
fn lease(tx : @db.Tx, node : String) -> Lease raise {
  match
    tx.query(
      "SELECT port,tag,revision,due,failures,last,imported FROM udp_leases WHERE uid=? AND node=?",
      [Int(uid()), Text(node)],
    ) {
    [r] =>
      {
        port: r.int(0),
        tag: r.text(1),
        revision: r.int64(2),
        due: r.int64(3),
        failures: r.int(4),
        imported: @json.parse(r.text(6)),
        last: @json.parse(r.text(5)),
      }
    _ =>
      {
        port: -1,
        tag: "",
        revision: 0L,
        due: 0L,
        failures: 0,
        imported: Json::null(),
        last: Json::null(),
      }
  }
}

///|
/// Hold the same account lock across the router exchange, Rex replacement
/// and confirmed changes. A release cannot race an in-flight renewal.
async fn account_lock(home : String) -> @fs.File {
  let file = @fs.open(
    home + "/.dockhand-rex.lock",
    mode=ReadWrite,
    create_mode=OpenOrCreate,
    permission=0o600,
  )
  file.lock(Exclusive)
  file
}

///|
async fn mapping(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  request : @core.Request,
) -> @core.Answer {
  guard request is Mapping(verb~, node~, port~, psid~, confirm~, dry_run~) else {
    abort("expected mapping")
  }
  let lock = if confirm is Some(_) {
    Some(account_lock(manager(db).home))
  } else {
    None
  }
  defer (if lock is Some(f) { f.close() })
  let (before, cursor) = store.read(tx => (lease(tx, node), tx.cursor()))
  if verb == "inspect" {
    return report({
      "mapping": "inspect",
      "node": Json::string(node),
      "imported": before.imported,
      "enabled": Json::boolean(before.port >= 0),
      "port": ToJson::to_json(before.port),
      "revision": ToJson::to_json(before.revision),
      "cursor": Json::string(cursor),
      "failures": ToJson::to_json(before.failures),
      "due": Json::number(before.due.to_double()),
      "last": before.last,
      "reachable": Json::null(),
      "live": observe_mapping(store, manager(db), node, before, false),
    })
  }
  fn blocked(reason : String) {
    @core.Answer::refuse(
      PlanChanged,
      reason,
      "Run dockhand mapping inspect " +
      node +
      " and dockhand service status. Follow dockhand mapping --help before reviewing again.",
    )
  }
  let mut imported = before.imported
  let target = match verb {
    "release" => {
      imported = Json::null()
      -1
    }
    "import" => {
      if imported is Null {
        if before.port >= 0 {
          return blocked("Renewal already enabled.")
        }
        let live = observe_mapping(
          store,
          manager(db),
          node,
          before,
          false,
          redact=true,
        )
        guard @core.import_binding(live) is Some(binding) else {
          return blocked(
            "Need the previous job and one finite UDP mapping for this listener.",
          )
        }
        imported = binding
      }
      before.port
    }
    _ if imported is Null => @core.mapping_port(port, psid)
    _ => {
      if port is Some(_) || psid is Some(_) {
        return blocked("An import fixes the external port. Omit port and PSID.")
      }
      if before.port < 0 {
        let m = manager(db)
        let unit = store.read(installed)
        let ready = (unit.desired == "running" &&
        unit.pending == "" &&
        @fs.exists(m.path) &&
        @fs.read_text(m.path) == m.unit(unit.build) &&
        m.state() == "running") catch {
          _ => false
        }
        let live = observe_mapping(store, m, node, before, false, redact=true)
        if !@core.can_handoff(imported, live, ready) {
          return blocked(
            "Check scheduler, job absence, lease expiry, gateway and binding.",
          )
        }
      }
      @core.import_port(imported)
    }
  }
  let changed = target != before.port || imported != before.imported
  let fields : Map[String, Json] = {
    "mapping": Json::string(verb),
    "imported": imported,
    "node": Json::string(node),
    "port": ToJson::to_json(target),
    "revision": ToJson::to_json(before.revision),
    "changed": Json::boolean(changed),
  }
  if changed && verb == "import" {
    fields["undo"] = [Json::string("dockhand mapping release " + node)]
  } else if changed {
    fields["undo"] = Json::null()
    fields["irreversible"] = "Cleared import evidence, router lease time and forwarded packets cannot be restored."
  }
  let effect = Json::object(fields)
  if dry_run {
    return report(effect)
  }
  let line = "dockhand mapping " +
    verb +
    " " +
    node +
    (if port is Some(p) { " --port " + p } else { "" }) +
    (if psid is Some(s) { " --psid " + s } else { "" })
  reviewed(
    store,
    caller,
    Mapping(verb~, node~, port~, psid~, confirm=None, dry_run=false),
    confirm,
    line,
    tx => {
      if lease(tx, node).revision == before.revision {
        effect.stringify()
      } else {
        "stale"
      }
    },
    tx => {
      if changed {
        tx.execute(
          (
            #|INSERT INTO udp_leases(uid,node,port,imported,tag,revision) VALUES(?,?,?,?,lower(hex(randomblob(12))),1)
            #|ON CONFLICT(uid,node) DO UPDATE SET port=excluded.port,imported=excluded.imported,
            #|revision=revision+1,due=0,failures=0,last='null'
          ),
          [Int(uid()), Text(node), Int(target), Text(imported.stringify())],
        )
        tx.change(
          kind="mapping",
          id=node,
          from=Some(ToJson::to_json(before.port)),
          to=Some(effect),
        )
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run~,
    direct=!changed,
  )
}

///|
fn due_leases(tx : @db.Tx) -> Array[String] raise {
  tx
  .query(
    (
      #|SELECT node FROM udp_leases,daemon WHERE uid=? AND port>=0 AND due<=?
      #|AND desired='running' AND pending='' ORDER BY node
    ),
    [Int(uid()), Int64(@jobs.clock(tx))],
  )
  .map(r => r.text(0))
}

///|
/// This clock runs independently of patrol and slow queued jobs.
async fn maintain(store : @db.Store, db : String) -> Unit {
  let m = manager(db)
  for ;; {
    for node in store.read(due_leases) {
      let lock = account_lock(m.home)
      defer lock.close()
      guard store.read(tx => {
          if due_leases(tx).contains(node) {
            Some((lease(tx, node), installed(tx), @jobs.clock(tx)))
          } else {
            None
          }
        })
        is Some((old, installed, at)) else {
        continue
      }
      let live : Json = if @fs.exists(m.path) &&
        @fs.read_text(m.path) == m.unit(installed.build) {
        observe_mapping(store, m, node, old, true)
      } else {
        { "result": "wrong_unit" }
      }
      let seconds = match live {
        { "result": "verified", "lease": Number(n, ..), .. } => n.to_int()
        _ => 0
      }
      let failures = @core.streak(old.failures, seconds > 0)
      let delay = if seconds > 0 {
        (seconds / 3).clamp(min=1, max=45)
      } else {
        5 << failures
      }
      let due = at + delay.to_int64() * 1000L
      let event : Json = {
        "at": Json::number(at.to_double()),
        "live": live,
        "due": Json::number(due.to_double()),
        "failures": ToJson::to_json(failures),
      }
      store.write(dry_run=false, tx => {
        tx.execute(
          "UPDATE udp_leases SET last=?,failures=?,due=? WHERE uid=? AND node=?",
          [
            Text(event.stringify()),
            Int(failures),
            Int64(due),
            Int(uid()),
            Text(node),
          ],
        )
        tx.change(kind="lease", id=node, from=None, to=Some(event))
      })
      |> ignore
    }
    @async.sleep(1000)
  }
}
