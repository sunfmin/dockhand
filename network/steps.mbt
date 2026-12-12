///|
/// The caller's publisher compares and replaces just this managed subset.
/// Discovered direct endpoints and DERP are always outside that set.
fn Paths::publication(
  p : Paths,
  restore : Bool,
  desired : Array[String],
) -> Json {
  fn resolve(names : Array[String]) {
    ToJson::to_json(
      names.map(n => {
        p.entries[p.entries.search_by(e => e.name == n).unwrap()].endpoint
      }),
    )
  }
  {
    "action": if restore {
      "restore"
    } else {
      "publish"
    },
    "at": "b",
    "node": Json::string(p.node),
    "expected": resolve(if restore { p.published } else { p.previous }),
    "endpoints": resolve(desired),
    "authorized": Json::boolean(p.can_publish),
  }
}

///|
/// Never request force. The real restart command verifies identity,
/// work and the account lock again on confirmation.
fn Paths::restart_step(p : Paths) -> Json {
  if @core.may_stop(p.restart != "unknown", p.restart == "busy", false) {
    {
      "action": "restart",
      "at": "b",
      "command": "dockhand rex restart --dry-run",
    }
  } else {
    { "action": "wait", "at": "b", "command": "dockhand rex inspect" }
  }
}

///|
/// Compensate completed effects only. Restore advertisements before
/// releasing any new listener, newest first. Replacement cannot undo a PID.
fn Paths::rollback(p : Paths) -> Array[Json] {
  let steps = []
  if p.published_ms > 0 && p.published != p.previous {
    steps.push(p.publication(true, p.previous))
    if p.restarted_ms > 0 {
      steps.push(p.restart_step())
    }
  }
  let created = p.entries.filter(e => e.forward == "created")
  created.sort_by_key(e => -e.since_ms)
  for e in created {
    let id = e.route(p.target).id
    steps.push({
      "action": "remove_created",
      "at": Json::string(e.name),
      "check": Json::string("dockhand relay inspect " + id),
      "command": Json::string("dockhand relay uninstall " + id + " --dry-run"),
    })
  }
  steps
}

///|
/// Offer only the next effect. After publication use readback and
/// retest receipts instead of starting a new election during cutover.
fn Paths::step(
  p : Paths,
  rows : Array[Quality],
  desired : Array[String],
  missing : Array[String],
  pending : Array[String],
  failed : Bool,
) -> Json {
  let switched = p.published_ms > 0
  if p.failed ||
    (
      switched &&
      (
        p.published != desired ||
        !missing.is_empty() ||
        failed ||
        p.entries.any(e => {
          p.published.contains(e.name) && e.quality(p.now_ms).state == "down"
        })
      )
    ) {
    return { "action": "rollback" }
  }
  if rows.any(q => q.state == "denied" && p.previous.contains(q.name)) ||
    !p.test_a ||
    !p.test_b ||
    !p.can_publish {
    return {
      "action": "blocked",
      "publish_b": Json::boolean(p.can_publish),
      "test_a": Json::boolean(p.test_a),
      "test_b": Json::boolean(p.test_b),
    }
  }
  if switched {
    if p.published != p.previous && p.restart != "none" && p.restarted_ms == 0 {
      return p.restart_step()
    }
    if pending.is_empty() {
      return { "action": "verified" }
    }
    return { "action": "retest", "from": ToJson::to_json(pending) }
  }
  for i, q in rows {
    let e = p.entries[i]
    let route = e.route(p.target)
    if q.state == "absent" {
      return {
        "action": "deploy",
        "at": Json::string(q.name),
        "check": Json::string("dockhand relay inspect " + route.id),
        "command": Json::string(route.line("deploy") + " --dry-run"),
      }
    }
    if q.state == "verify" || q.state == "stale" {
      return {
        "action": "verify_inbound",
        "at": Json::string(q.name),
        "command": Json::string("dockhand relay inspect " + route.id),
        "endpoint": Json::string(q.endpoint),
      }
    }
  }
  if desired == p.previous {
    return { "action": "retain" }
  }
  if !missing.is_empty() {
    return { "action": "baseline", "from": ToJson::to_json(missing) }
  }
  if p.restart is ("busy" | "unknown") {
    return p.restart_step()
  }
  p.publication(false, desired)
}
