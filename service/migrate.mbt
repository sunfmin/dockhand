///|
fn move_error(reason : String) -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    reason,
    "Run dockhand migrate --help. Check the batch, checksum, optokens, private home, free space and destination login. Repair the failed step and review it again.",
  )
}

///|
async fn Reservation::scan(
  r : Reservation,
  name : String,
  mode : String,
) -> @core.Home {
  let raw = r.system(name, "dev", extra=[home_script, mode])
  let home : @core.Home = @json.from_json(@json.parse(raw))
  guard home.files >= 0L && home.bytes >= 0L && @core.checksum(home.hash) else {
    fail("scan")
  }
  home
}

///|
async fn open_parcel(path : String) -> @fs.File {
  guard @fs.kind(path, follow_symlink=false) == Regular else {
    fail("artifact")
  }
  @fs.open(path, mode=ReadOnly)
}

///|
fn selected(
  tx : @db.Tx,
  selection : @core.Selection,
) -> Array[Array[String]] raise {
  let templates = catalog(tx, true)
  selection.templates
  .filter(t => t != "none")
  .map(t => {
    guard templates.get(t) is Some(row) else { fail("missing template") }
    @json.from_json(row)
  })
}

///|
async fn tools_ready(
  store : @db.Store,
  r : Reservation,
  name : String,
  m : @core.Manifest,
) -> Bool {
  guard @core.compose(m.pins.flatten()) is Ok(pins) else { return false }
  if pins.is_empty() {
    return true
  }
  let sources = store.read(tx => catalog(tx, false))
  let packages = pins.map(pin => package_for(sources, pin))
  guard r.dev_run(name, packages, m.selection.proxy, None) is Some(view) else {
    return false
  }
  view.state == "active" &&
  view.proxy != "offline" &&
  view.rows.iter().all(row => row.login != "handoff")
}

///|
/// Each review, including confirmation, repeats the filesystem and
/// session checks. A comparison reports drift without accepting it.
async fn destination(
  store : @db.Store,
  r : Reservation,
  dev : Development,
  c : @core.Migration,
  m : @core.Manifest,
  fields : Map[String, Json],
) -> @core.Answer? {
  if c.verb == "import" && r.phase == "prepared" {
    let current = r.scan(c.name, "compare") catch {
      _ =>
        return Some(
          move_error(
            "Check destination ownership, permissions and links before resuming.",
          ),
        )
    }
    fields["before"] = Json::string(current.hash)
    let free = r.system(c.name, "dev", extra=[
      home_script,
      "capacity",
      (m.home.bytes - current.bytes).to_string(),
    ])
    if free != "enough" {
      return Some(
        move_error("Insufficient free space in the destination home."),
      )
    }
  } else {
    if r.phase == "prepared" {
      return Some(move_error("Finish import before comparison or activation."))
    }
    let same = r.scan(c.name, "compare") catch {
      _ => return Some(move_error("Destination files or permissions differ."))
    }
    let ready = dev.active == m.selection &&
      dev.desired == m.selection &&
      store.read(tx => selected(tx, dev.active)) == m.pins
    fields["home_matches"] = Json::boolean(same == m.home)
    fields["templates_match"] = Json::boolean(ready)
    if c.verb != "compare" && same != m.home {
      return Some(
        move_error("The imported home changed. No files were replaced."),
      )
    }
    if c.verb == "switch" || c.verb == "verify" {
      guard ready &&
        tools_ready(store, r, c.name, m) &&
        r.system(c.name, "dev", extra=[home_script, "accept"]) == "accepted" else {
        return Some(
          move_error(
            "Apply matching templates, log in on the destination and authorize private Rex with HTTPS before acceptance.",
          ),
        )
      }
      fields["login"] = "verified"
      fields["rex"] = "verified"
    }
  }

  None
}

///|
async fn migrate(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  c : @core.Migration,
) -> @core.Answer {
  let provisioning = c.verb == "prepare"
  let account_command : @core.AccountCommand = {
    verb: if c.verb == "prepare" {
      "add"
    } else {
      "suspend"
    },
    name: c.name,
    port_base: c.port_base,
    confirm: c.confirm,
    dry_run: c.dry_run,
    keep_home: false,
  }
  if c.verb == "withdraw" {
    return account(store, caller, db, account_command, migration=Some(c))
  }
  let lock = if provisioning { None } else { users_lock(db, c.confirm) }
  defer (if lock is Some(f) { f.close() })
  let source = c.verb is ("export" | "handoff")
  let (prior, dev, cursor) = store.read(tx => {
    (
      reservation(tx, c.name, add=provisioning, port_base=c.port_base),
      development(tx, c.name),
      tx.cursor(),
    )
  })
  guard prior is Some(r) &&
    (provisioning || (r.state == "active" && r.pending == "")) &&
    (source || provisioning || r.batch == c.batch) else {
    return move_error(
      "Use an active source or prepare a new destination for this batch.",
    )
  }
  let machine = r.system(c.name, "machine")
  guard machine.length() == 36 &&
    machine.iter().all(ch => ch is ('0'..<='9' | 'a'..<='f' | 'A'..<='F' | '-')) else {
    return move_error("Cannot verify the Mac, account or private home.")
  }
  let origin = digest(@utf8.encode(c.batch + machine.to_lower()))
  let identity = digest(@utf8.encode(c.batch + r.guid))
  let path = @fs.realpath(db) + "." + c.batch + ".home"
  let exporting = c.verb == "export"
  let exists = @fs.exists(path)
  let preview = exporting && c.dry_run && !exists
  let key = if preview {
    None
  } else {
    backup_key(field="DOCKHAND_MIGRATION_KEY")
  }
  if !preview && key is None {
    return move_error(
      "Set a Fernet key in DOCKHAND_MIGRATION_KEY in the dockhand optokens profile.",
    )
  }
  let input = if exporting && !exists {
    None
  } else {
    Some(
      open_parcel(path) catch {
        _ =>
          return move_error(
            "Missing or unsafe artifact. Check the transfer path.",
          )
      },
    )
  }
  defer (if input is Some(f) { f.close() })
  let observed = if exporting {
    Some(
      r.scan(c.name, "scan") catch {
        _ =>
          return move_error(
            "Unsafe or unreadable home data. Remove links, sockets and secrets from the transfer set.",
          )
      },
    )
  } else {
    None
  }
  let (m, sha) = if input is None {
    let home = observed.unwrap()
    let manifest : @core.Manifest = {
      kind: "dockhand.home",
      version: 1,
      name: c.name,
      batch: c.batch,
      origin,
      account: identity,
      base: r.base,
      home,
      selection: dev.active,
      pins: store.read(tx => selected(tx, dev.active)),
    }
    (manifest, "")
  } else {
    parcel(input.unwrap(), key.unwrap(), c) catch {
      _ =>
        return move_error(
          "Missing, corrupt or unauthenticated artifact. Check its name and batch.",
        )
    }
  }
  if source {
    if m.origin != origin ||
      m.account != identity ||
      (
        exporting &&
        sha != "" &&
        (dev.active != m.selection || observed != Some(m.home))
      ) {
      return move_error(
        "This batch already holds a different snapshot. Choose a new batch.",
      )
    }
  } else {
    if m.origin == origin ||
      m.account == identity ||
      sha != (if provisioning { c.sha256 } else { r.checksum }) {
      return move_error(
        "Same machine, reused identity or wrong artifact checksum.",
      )
    }
    if provisioning {
      return account(store, caller, db, account_command, migration=Some(c))
    }
  }
  let fields : Map[String, Json] = {
    "migrate": Json::string(c.verb),
    "name": Json::string(c.name),
    "batch": Json::string(c.batch),
    "artifact": Json::string(path),
    "sha256": Json::string(sha),
    "snapshot": Json::string(m.home.hash),
    "files": Json::number(m.home.files.to_double()),
    "bytes": ToJson::to_json(m.home.bytes),
    "source_port_base": ToJson::to_json(m.base),
    "port_base": ToJson::to_json(r.base),
    "uid": ToJson::to_json(r.uid()),
    "permission": "standard",
    "selection": ToJson::to_json(m.selection),
    "pins": ToJson::to_json(m.pins),
    "apply": Json::string(m.selection.apply_line(c.name)),
    "revision": ToJson::to_json(r.revision),
    "phase": Json::string(r.phase),
  }
  let effect = Json::object(fields)
  let importing = c.verb == "import"
  let switching = c.verb == "switch"
  let changed = if exporting {
    !exists
  } else if importing {
    r.phase == "prepared"
  } else {
    switching && r.phase != "switched"
  }
  if !source && destination(store, r, dev, c, m, fields) is Some(error) {
    return error
  }
  if !exporting && !importing && !switching {
    fields["cursor"] = Json::string(cursor)
    return report(effect)
  }
  fields["changed"] = Json::boolean(changed)
  if changed {
    c.recovery(fields)
  }
  if c.dry_run || (!changed && c.confirm is None) {
    return report(effect)
  }
  let request = @core.Request::Migrate({ ..c, confirm: None, })
  let target = if switching { "switched" } else { "imported" }
  fn finish_move(tx : @db.Tx) -> Unit raise {
    tx.execute("UPDATE accounts SET phase=?,revision=revision+1 WHERE name=?", [
      Text(target),
      Text(c.name),
    ])
    tx.change(
      kind="migration",
      id=c.name,
      from=Some(Json::string(r.phase)),
      to=Some(Json::string(target)),
    )
    fields["phase"] = Json::string(target)
    fields["revision"] = ToJson::to_json(r.revision + 1L)
    record(tx, caller, request, effect)
  }
  let result = reviewed(
    store,
    caller,
    request,
    c.confirm,
    c.line(),
    tx => {
      if reservation(tx, c.name) == prior &&
        development(tx, c.name).revision == dev.revision {
        effect.stringify()
      } else {
        "changed"
      }
    },
    tx => {
      if switching && changed {
        finish_move(tx)
      }
      report(effect)
    },
    dry_run=false,
  )
  guard result is Report(..) && c.confirm is Some(_) && changed && !switching else {
    return result
  }
  try {
    let sum = exchange(r, c, path, key.unwrap(), m, input)
    if exporting {
      fields["sha256"] = Json::string(sum)
      store.write(dry_run=false, tx => record(tx, caller, request, effect))
      |> ignore
    } else {
      guard r.scan(c.name, "compare") == m.home else { fail("readback") }
      store.write(dry_run=false, finish_move) |> ignore
    }
    report(effect)
  } catch {
    _ =>
      move_error(
        "Incomplete transfer. Check for conflicts and free space. Review again to resume verified files.",
      )
  }
}
