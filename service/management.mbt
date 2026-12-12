///|
/// Recheck the exact grant inside a write, even if the operator has
/// since received another credential with the same name.
fn current(tx : @db.Tx, caller : @core.Caller) -> Bool raise {
  if caller == @core.here {
    return true
  }
  guard caller is Operator(name~, credential~, ..) else { return false }
  @operators.live(tx, operator=name).any(c => c.id == credential)
}

///|
fn scope(tx : @db.Tx, id : String) -> @core.Grant raise {
  match
    tx.query("SELECT host,duties,peer FROM grants WHERE credential=?", [
      Text(id),
    ]) {
    [row] => { host: row.text(0), duties: row.text(1), peer: row.text(2), }
    _ => @core.unscoped
  }
}

///|
async fn environment(store : @db.Store, user : String) -> @core.Answer {
  let view = @local.collect(source="system", timeout_ms=3000)
  let (dev, rex) = store.read(tx => {
    if !tx
      .query(
        "SELECT 1 FROM accounts WHERE name=? AND (state<>'active' OR pending<>'' OR phase NOT IN ('','switched'))",
        [Text(user)],
      )
      .is_empty() {
      return (false, false)
    }
    guard @operators.live(tx, operator=user) is [held] && held.role == "user" else {
      return (false, false)
    }
    let grant = scope(tx, held.id)
    guard view.sightings.length() > 0 &&
      host_id(view.sightings[0]) == grant.host &&
      intents(tx).get(grant.host) is Some(state) else {
      return (false, false)
    }
    let active = state.duties.split(",").collect()
    (
      grant.covers("dev") && active.contains("dev"),
      grant.covers("rex") && active.contains("rex"),
    )
  })
  let report : Json = {
    "environment": Json::string(user),
    "dev": Json::boolean(dev),
    "rex": Json::boolean(rex),
  }
  Report(report=report.stringify())
}

///|
/// Bind a review to the authenticated credential, including across a
/// revoke and reissue under the same name.
fn reviewed(
  store : @db.Store,
  caller : @core.Caller,
  request : @core.Request,
  confirm : String?,
  line : String,
  decide : (@db.Tx) -> String raise,
  apply : (@db.Tx) -> @core.Answer raise,
  dry_run~ : Bool,
  direct~ : Bool = false,
) -> @core.Answer raise {
  fn authorized(tx : @db.Tx) -> @core.Answer raise {
    if !current(tx, caller) {
      return denied(RoleNeeded, request)
    }
    apply(tx)
  }
  if dry_run || (direct && confirm is None) {
    return store.write(dry_run~, authorized).0
  }
  let who = match caller {
    Operator(credential~, ..) => caller.who() + "/" + credential
    Anyone => ""
  }
  let wire = ToJson::to_json(request)
  if confirm is Some(id) {
    return @operators.confirmed(
      store,
      id~,
      who~,
      request=wire,
      decide,
      authorized,
    )
  }
  let plan = @operators.plan(store, who~, request=wire, decide)
  Planned(
    plan=plan.plan,
    plan_id=plan.id,
    plan_expires=plan.expires,
    confirm="\{line} --confirm \{plan.id}",
  )
}

///|
fn Intent::json(self : Intent) -> Json {
  {
    "duties": Json::string(self.duties),
    "revision": Json::number(self.revision.to_double()),
  }
}

///|
fn intent(tx : @db.Tx, host : String) -> Intent raise {
  intents(tx).get(host).unwrap_or({ duties: "", revision: 0L, })
}

///|
/// Compare the full prior set and revision under BEGIN IMMEDIATE.
/// Keep the revision after removal so a stale undo cannot match again.
async fn manage(
  store : @db.Store,
  caller : @core.Caller,
  change : @core.Change,
  restore~ : (String, Key)? = None,
) -> @core.Answer {
  let host = change.host
  let duties = @core.canonical(change.duties)
  let view = @local.collect(source="system", timeout_ms=3000)
  let (request, line) = match restore {
    None => (@core.Request::Manage({ ..change, confirm: None, }), change.line())
    Some((archive, _)) =>
      (
        @core.Request::Restore(
          archive~,
          host~,
          confirm=None,
          dry_run=change.dry_run,
        ),
        "dockhand restore - --host \{host}",
      )
  }
  let previous = store.read(tx => intent(tx, host))
  if !(view.sightings.length() > 0 &&
    view.sightings[0].is_self &&
    host_id(view.sightings[0]) == host) &&
    !(restore is None &&
    duties == "" &&
    previous.revision > 0L &&
    caller == @core.here) {
    return @core.Answer::refuse(
      RoleNeeded,
      "Only this machine can manage its own host.",
      "Use dockhand ls and target self on the serving machine.",
    )
  }
  if caller is Operator(role=Admin, grant~, ..) &&
    !(grant.covers(previous.duties) && grant.covers(duties)) {
    return denied(RoleNeeded, request)
  }
  let changed = previous.duties != duties
  let after = if changed {
    Intent::{ duties, revision: previous.revision + 1L, }
  } else {
    previous
  }
  let undo : @core.Change = {
    host,
    duties: previous.duties,
    reason: "rollback",
    revision: Some(after.revision.to_string()),
    dry_run: false,
    confirm: None,
  }
  let fields : Map[String, Json] = {
    "management": Json::string(host),
    "before": previous.json(),
    "after": after.json(),
    "changed": Json::boolean(changed),
    "reason": Json::string(change.reason),
  }
  if changed {
    fields["undo"] = [Json::string(undo.line())]
  }
  let report = Json::object(fields)
  fn apply(tx : @db.Tx) -> @core.Answer raise {
    if intent(tx, host) != previous ||
      (
        changed &&
        change.revision is Some(v) &&
        v != previous.revision.to_string()
      ) {
      return @core.Answer::refuse(
        PlanChanged,
        "The host revision changed.",
        "Run dockhand inspect \{host} and review again.",
      )
    }
    if changed {
      if restore is Some((_, key)) {
        // The preview exercises the same insertion in a rolled-back write.
        let id = change.confirm.unwrap_or("preview")
        let copy = key.archive(tx, previous)
        let saved = tx.query(
          "INSERT INTO rollbacks VALUES(?,?) RETURNING plan",
          [Text(id), Text(copy)],
        )
        guard saved is [_] else { fail("rollback copy unavailable") }
        if !change.dry_run {
          fields["rollback"] = Json::string(id)
        }
      }
      tx.execute("INSERT OR REPLACE INTO management VALUES(?,?,?)", [
        Text(host),
        Text(duties),
        Int64(after.revision),
      ])
      tx.change(
        kind="management",
        id=host,
        from=Some(previous.json()),
        to=Some(after.json()),
      )
    }
    let observed = intent(tx, host)
    guard observed.duties == after.duties && observed.revision == after.revision else {
      fail("verification failed")
    }
    record(tx, caller, request, report)
    Report(report=report.stringify())
  }
  reviewed(
    store,
    caller,
    request,
    change.confirm,
    line,
    tx => {
      if intent(tx, host) != previous {
        return "revision changed"
      }
      report.stringify()
    },
    apply,
    dry_run=change.dry_run,
    direct=change.revision is Some(_) || !changed,
  )
}

///|
/// A stream may outlive the credential that opened it.
fn revoked(
  store : @db.Store,
  caller : @core.Caller,
) -> @core.Answer? raise @db.StoreError {
  if caller == @core.here || store.read(tx => current(tx, caller)) {
    return None
  }
  Some(
    @core.Answer::refuse(
      BadCredential,
      "Access was revoked.",
      "Ask the owner for a new grant.",
    ),
  )
}
