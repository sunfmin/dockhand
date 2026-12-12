///|
priv struct RexIntent {
  pin : String
  host : String
  node : String
  pending : String
  expected : String
  revision : Int64
}

///|
fn rex_intent(tx : @db.Tx) -> RexIntent raise {
  match
    tx.query(
      "SELECT pin,host,node,pending,expected,revision FROM rex WHERE uid=?",
      [Int64(uid().to_int64())],
    ) {
    [r] =>
      {
        pin: r.text(0),
        host: r.text(1),
        node: r.text(2),
        pending: r.text(3),
        expected: r.text(4),
        revision: r.int64(5),
      }
    _ =>
      { pin: "", host: "", node: "", pending: "", expected: "", revision: 0L, }
  }
}

///|
fn rex_failed(reason : String) -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    reason,
    "Run dockhand rex inspect. Check the user manager, PATH and socket owner. Close competing clients and review repair again. Only the account holder may log in or pair.",
  )
}

///|
async fn rex(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  verb : String,
  force : Bool,
  confirm : String?,
  dry_run : Bool,
) -> @core.Answer {
  let m = manager(db, label=REX_LABEL) catch {
    _ => return rex_failed("Cannot locate the user manager.")
  }
  let lock = if confirm is Some(_) {
    let file = @fs.open(
      m.home + "/.dockhand-rex.lock",
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=0o600,
    )
    file.lock(Exclusive)
    Some(file)
  } else {
    None
  }
  defer (if lock is Some(f) { f.close() })
  let (old, cursor) = store.read(tx => (rex_intent(tx), tx.cursor()))
  let mut v = m.observe_rex() catch {
    _ => return rex_failed("Malformed Rex observation.")
  }
  let unit = @fs.exists(m.path)
  let reading = verb is ("ls" | "inspect")
  if reading {
    let info : Map[String, Json] = {
      "rex": Json::string(verb),
      "uid": ToJson::to_json(uid()),
      "cursor": Json::string(cursor),
      "pin": Json::string(old.pin),
      "pending": Json::string(old.pending),
      "unit": Json::boolean(unit),
    }
    if verb == "ls" {
      info["instances"] = if v.socket == "absent" {
        []
      } else {
        [ToJson::to_json(v)]
      }
    } else {
      guard ToJson::to_json(v) is Object(view) else { fail("invalid view") }
      for key, value in view {
        info[key] = value
      }
      info["busy"] = if v.connections < 0 {
        Json::null()
      } else {
        Json::boolean(v.busy())
      }
      info["log_levels"] = m.rex_logs(v)
      info["cli_version"] = Json::string(rex_version("rex") catch { _ => "" })
    }
    return report(Json::object(info))
  }
  if !dry_run && !force && v.busy() {
    for _ in 0..<3 {
      @async.sleep(200)
      v = m.observe_rex()
      if !v.busy() {
        break
      }
    }
  }
  if !@core.may_stop(v.verified() || v.socket == "absent", v.busy(), force) {
    if v.verified() && v.busy() {
      return report({
        "rex": Json::string(verb),
        "changed": false,
        "result": "waiting",
        "work": ToJson::to_json(v),
      })
    }
    return rex_failed("Cannot verify the local socket, service PID and work.")
  }
  let file = if unit && @fs.kind(m.path, follow_symlink=false) == Regular {
    @fs.read_text(m.path)
  } else {
    ""
  }
  let owned = old.pin != "" && file == m.rex_unit(old.pin)
  if (unit && !owned && !(old.pending != "" && file == m.rex_unit(old.pending))) ||
    (v.manager == REX_LABEL && old.pin == "" && old.pending == "") ||
    (v.host != "" && old.host != "" && old.host != v.host) ||
    (v.node != "" && old.node != "" && old.node != v.node) {
    return rex_failed(
      "Unexpected unit or identity. Preserve the existing instance.",
    )
  }
  if v.manager != "" && v.manager != REX_LABEL {
    let native = m.desktop(v) catch {
      _ => return rex_failed("Unrecognized desktop job.")
    }
    guard @fs.exists(native) &&
      @fs.kind(native, follow_symlink=false) == Regular else {
      return rex_failed("Missing previous desktop unit.")
    }
  }
  if old.pin == "" && old.pending == "" && verb != "install" {
    return @core.Answer::usage("Run dockhand rex install first.")
  }
  if v.network == "login_required" {
    return rex_failed(
      "The account holder must complete Rex network login or approval.",
    )
  }
  let recovering = old.pending != ""
  let source = if (recovering && !@fs.exists(m.pin(old.pending))) ||
    (!recovering && (verb == "upgrade" || old.pin == "")) {
    executable("rex").unwrap_or("")
  } else {
    m.pin(if recovering { old.pending } else { old.pin })
  }
  let (hash, version) = try {
    if old.pin != "" {
      m.check_pin(old.pin) |> ignore
    }
    (digest(@fs.read_binary(source)), rex_version(source))
  } catch {
    _ => return rex_failed("Candidate or rollback executable unavailable.")
  }
  if recovering && hash != old.pending {
    return rex_failed("Restore the previously reviewed candidate on PATH.")
  }
  let changed = verb == "restart" ||
    !owned ||
    old.pending != "" ||
    old.pin != hash ||
    v.manager != REX_LABEL ||
    v.version != version ||
    v.pairing != "ready"
  let fields : Map[String, Json] = {
    "rex": Json::string(verb),
    "uid": ToJson::to_json(uid()),
    "changed": Json::boolean(changed),
    "force": Json::boolean(force),
    "before": ToJson::to_json(v),
    "previous_pin": Json::string(old.pin),
    "pin": Json::string(hash),
    "version": Json::string(version),
    "revision": ToJson::to_json(old.revision),
  }
  if changed {
    fields["undo"] = Json::null()
    fields["irreversible"] = "Replacing a server cannot restore running processes or live connections."
  }
  let effect = Json::object(fields)
  let request = @core.Request::Rex(verb~, force~, confirm=None, dry_run=false)
  let line = "dockhand rex " + verb + (if force { " --force" } else { "" })
  let baseline : @core.RexView = if old.expected == "" {
    v
  } else {
    @json.from_json(@json.parse(old.expected))
  }
  let expected = {
    ..baseline,
    host: if old.host == "" {
      baseline.host
    } else {
      old.host
    },
    node: if old.node == "" {
      baseline.node
    } else {
      old.node
    },
  }
  let answer = reviewed(
    store,
    caller,
    request,
    confirm,
    line,
    tx => {
      if rex_intent(tx).revision != old.revision {
        return "state changed"
      }
      effect.stringify()
    },
    tx => {
      if changed {
        tx.execute(
          "INSERT INTO rex(uid,pending,expected,revision) VALUES(?,?,?,?) ON CONFLICT(uid) DO UPDATE SET pending=excluded.pending,expected=excluded.expected,revision=excluded.revision",
          [
            Int64(uid().to_int64()),
            Text(hash),
            Text(ToJson::to_json(expected).stringify()),
            Int64(old.revision + 1L),
          ],
        )
        tx.change(
          kind="rex_plan",
          id="\{uid()}",
          from=None,
          to=Some(Json::string(verb)),
        )
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run~,
    direct=!changed,
  )
  guard !dry_run && changed && answer is Report(..) && confirm is Some(ticket) else {
    return answer
  }
  let mut stopped = false
  let mut backup = ""
  let mut after = v
  let outcome = try {
    m.stage_rex(hash, source, version)
    if recovering &&
      file == m.rex_unit(hash) &&
      v.replaces(expected, REX_LABEL, version) {
      guard m.observe_rex() == v else { fail("work changed") }
    } else {
      m.stop_rex(v)
      stopped = true
      backup = m.backup_rex(if v.pid == 0 { expected } else { v }, ticket)
      guard m.observe_rex().socket == "absent" else { fail("socket acquired") }
      m.install_unit(Some(m.rex_unit(hash)))
      after = m.accept_rex(expected, REX_LABEL, version)
    }
    if after.network == "login_required" {
      "login_required"
    } else {
      "verified"
    }
  } catch {
    _ =>
      try {
        if stopped {
          m.rollback_rex(v, old.pin, backup, ticket)
        } else if m.observe_rex() != v {
          fail("state changed")
        }
        "rolled_back"
      } catch {
        _ => "incomplete"
      }
  }
  let success = outcome is ("verified" | "login_required")
  let evidence : Json = {
    "rex": Json::string(verb),
    "result": Json::string(outcome),
    "instance": Json::string(after.instance),
  }
  store.write(dry_run=false, tx => {
    if outcome != "incomplete" {
      tx.execute(
        "UPDATE rex SET pin=?,host=?,node=?,pending='',expected='',revision=revision+1 WHERE uid=?",
        [
          Text(if success { hash } else { old.pin }),
          Text(if success { after.host } else { old.host }),
          Text(if success { after.node } else { old.node }),
          Int64(uid().to_int64()),
        ],
      )
    }
    tx.change(kind="rex", id="\{uid()}", from=None, to=Some(evidence))
    record(tx, caller, request, evidence)
  })
  |> ignore
  if !success {
    return rex_failed("Rex transition failed (\{outcome}).")
  }
  fields["result"] = Json::string(outcome)
  fields["after"] = ToJson::to_json(after)
  fields["sessions_restored"] = Json::boolean(!expected.sessions.is_empty())
  fields["tasks_resumed"] = Json::null()
  report(Json::object(fields))
}
