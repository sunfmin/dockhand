///|
priv struct Installation {
  desired : String
  build : String
  pending : String
  candidate : String
  revision : Int64
}

///|
fn installed(tx : @db.Tx) -> Installation raise {
  guard tx.query(
      "SELECT desired,build,pending,candidate,revision FROM daemon",
      [],
    )
    is [row] else {
    fail("missing scheduler intent")
  }
  {
    desired: row.text(0),
    build: row.text(1),
    pending: row.text(2),
    candidate: row.text(3),
    revision: row.int64(4),
  }
}

///|
fn idle(tx : @db.Tx) -> Bool raise {
  tx
  .query("SELECT 1 FROM jobs WHERE status IN ('running','queued') LIMIT 1", [])
  .is_empty()
}

///|
fn unavailable(message : String) -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    message,
    "Check the user manager, HOME and --db. Run dockhand service status and review again.",
  )
}

///|
async fn lifecycle(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  verb : String,
  confirm : String?,
  dry_run : Bool,
) -> @core.Answer {
  let manager = manager(db) catch {
    _ => return unavailable("Cannot locate a safe user unit on this platform.")
  }
  // Serialize independent CLI and served confirmations, even across stores.
  let lock = if confirm is Some(_) {
    let lock = @fs.open(
      manager.home + "/.dockhand-service.lock",
      mode=ReadWrite,
      create_mode=OpenOrCreate,
      permission=0o600,
    )
    lock.lock(Exclusive)
    Some(lock)
  } else {
    None
  }
  defer (if lock is Some(file) { file.close() })
  let previous = store.read(installed)
  let before = previous.desired
  let state = manager.state() catch { _ => "unknown" }
  let present = @fs.exists(manager.path)
  let file = if present &&
    @fs.kind(manager.path, follow_symlink=false) == Regular {
    @fs.read_text(manager.path)
  } else {
    ""
  }
  let owned = (previous.build != "" && file == manager.unit(previous.build)) ||
    (previous.candidate != "" && file == manager.unit(previous.candidate))
  let backend = if manager.mac { "launchd" } else { "systemd" }
  if verb == "status" {
    return store.read(tx => {
      let previous = installed(tx)
      report({
        "service": "status",
        "manager": Json::string(backend),
        "desired": Json::string(previous.desired),
        "state": Json::string(state),
        "build": Json::string(previous.build),
        "pending": Json::string(previous.pending),
        "checks": Json::array(checks(tx)),
        "cursor": Json::string(tx.cursor()),
      })
    })
  }
  guard @core.target(verb, before) is Some(target) else {
    return @core.Answer::usage("Run dockhand service install first.")
  }
  if state == "unknown" ||
    (present && !owned) ||
    (!present && state != "stopped") {
    return unavailable("Manager unavailable or unit outside this store.")
  }
  let exe = if @env.args()[0].contains("/") {
    @env.args()[0]
  } else {
    executable(@env.args()[0]).unwrap_or("")
  }
  let build = if target == "absent" {
    ""
  } else if before == "absent" || verb == "upgrade" {
    build_of(exe)
  } else {
    previous.build
  }
  let changed = before != target ||
    build != previous.build ||
    previous.pending != "" ||
    (if target == "running" {
      state != "running" || !owned
    } else {
      file != "" || state != "stopped"
    })
  let upgrade = verb == "upgrade" && changed
  if upgrade &&
    (
      !store.read(idle) ||
      !(manager.compatible(previous.build) catch { _ => false })
    ) {
    return unavailable(
      "Upgrade needs idle jobs and a runnable previous build for rollback.",
    )
  }
  let request = @core.Request::Service(
    verb~,
    id=None,
    confirm=None,
    dry_run=false,
  )
  let fields : Map[String, Json] = {
    "service": Json::string(verb),
    "manager": Json::string(backend),
    "changed": Json::boolean(changed),
    "before": Json::string(before),
    "after": Json::string(target),
    "state": Json::string(state),
    "build": Json::string(build),
    "previous_build": Json::string(previous.build),
    "revision": Json::number(previous.revision.to_double()),
    "policy": Json::string(if upgrade { "idle_rollback" } else { "approval" }),
  }
  if changed {
    match @core.recovery(verb, before, target) {
      Ok(line) => fields["undo"] = [Json::string(line)]
      Err(reason) => {
        fields["undo"] = Json::null()
        fields["irreversible"] = Json::string(reason)
      }
    }
  }
  let effect = Json::object(fields)
  let answer = reviewed(
    store,
    caller,
    request,
    confirm,
    "dockhand service \{verb}",
    tx => {
      if installed(tx).revision != previous.revision || (upgrade && !idle(tx)) {
        return "state changed"
      }
      effect.stringify()
    },
    tx => {
      if changed {
        tx.execute(
          "UPDATE daemon SET pending=?,candidate=?,revision=revision+1",
          [Text(verb), Text(build)],
        )
        tx.change(kind="service_plan", id=LABEL, from=None, to=Some(effect))
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run~,
    direct=!changed,
  )
  if dry_run || !changed || !(answer is Report(..)) {
    return answer
  }
  let mut started = false
  let outcome = try {
    if build != "" && (before == "absent" || upgrade) {
      manager.stage(exe, build)
    }
    if target == "running" && build_of(manager.binary(build)) != build {
      fail("missing build")
    }
    started = true
    manager.apply(target, build)
    "verified"
  } catch {
    _ =>
      try {
        if started {
          manager.apply(before, previous.build)
        }
        "rolled_back"
      } catch {
        _ => "incomplete"
      }
  }
  let success = outcome == "verified"
  let final_state = if success { target } else { before }
  let final_build = if success { build } else { previous.build }
  store.write(dry_run=false, tx => {
    if outcome != "incomplete" {
      tx.execute(
        "UPDATE daemon SET desired=?,build=?,pending='',candidate='',revision=revision+1",
        [Text(final_state), Text(final_build)],
      )
    }
    let evidence : Json = {
      "object": Json::string(LABEL),
      "before": Json::string(before),
      "after": Json::string(final_state),
      "build": Json::string(final_build),
      "verification": Json::string(outcome),
    }
    tx.change(kind="service", id=LABEL, from=Some(effect), to=Some(evidence))
    record(tx, caller, request, evidence)
  })
  |> ignore
  if !success {
    return unavailable("Service transition failed (\{outcome}).")
  }
  if previous.build != "" && previous.build != build {
    @fs.remove(manager.binary(previous.build), allow_missing=true)
  }
  answer
}
