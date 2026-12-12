///|
fn dev_error(
  reason : String,
  fix~ : String = "Run dockhand dev catalog and select compatible revisions or register the missing source.",
) -> @core.Answer {
  @core.Answer::refuse(JobFailed, reason, fix)
}

///|
fn catalog(tx : @db.Tx, templates : Bool) -> Map[String, Json] raise {
  let data = Map([])
  let sql = if templates {
    "SELECT name,pins FROM templates ORDER BY name"
  } else {
    "SELECT pin,spec FROM packages ORDER BY pin"
  }
  for row in tx.query(sql, []) {
    data[row.text(0)] = @json.parse(row.text(1))
  }
  data
}

///|
fn register(
  store : @db.Store,
  caller : @core.Caller,
  c : @core.DevCommand,
) -> @core.Answer raise {
  let template = c.verb == "define"
  let spec = if template {
    guard @core.compose(c.pins[:].to_owned()) is Ok(pins) else {
      fail("invalid pins")
    }
    ToJson::to_json(pins)
  } else {
    let pkg : @core.Package = {
      pin: c.name,
      bytes: c.bytes,
      sha256: c.sha256,
      url: c.url,
      cents: c.cents,
    }
    ToJson::to_json(pkg)
  }
  let prior = store.read(tx => catalog(tx, template).get(c.name))
  if prior is Some(old) && old != spec {
    return dev_error(
      "Immutable entry already exists. Publish a different version.",
    )
  }
  let fields : Map[String, Json] = {
    "dev": Json::string(c.verb),
    "name": Json::string(c.name),
    "spec": spec,
    "changed": Json::boolean(prior is None),
  }
  if prior is None {
    fields["undo"] = Json::null()
    fields["irreversible"] = "Existing selections depend on immutable versions. Define another version to supersede it."
  }
  let effect = Json::object(fields)
  if c.dry_run {
    return report(effect)
  }
  let request = @core.Request::Dev({ ..c, confirm: None, })
  reviewed(
    store,
    caller,
    request,
    c.confirm,
    c.line(),
    tx => {
      if catalog(tx, template).get(c.name) == prior {
        effect.stringify()
      } else {
        "changed"
      }
    },
    tx => {
      if prior is None {
        let sql = if template {
          "INSERT INTO templates VALUES(?,?)"
        } else {
          "INSERT INTO packages VALUES(?,?)"
        }
        tx.execute(sql, [Text(c.name), Text(spec.stringify())])
        tx.change(kind="dev_" + c.verb, id=c.name, from=None, to=Some(spec))
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run=false,
    direct=prior is Some(_),
  )
}

///|
async fn dev(
  store : @db.Store,
  caller : @core.Caller,
  db : String,
  c : @core.DevCommand,
) -> @core.Answer {
  if c.verb == "catalog" {
    return store.read(tx => {
      report({
        "dev": "catalog",
        "templates": Json::object(catalog(tx, true)),
        "packages": Json::object(catalog(tx, false)),
        "cursor": Json::string(tx.cursor()),
      })
    })
  }
  if c.verb is ("define" | "source") {
    return register(store, caller, c)
  }
  let lock = users_lock(db, c.confirm)
  defer (if lock is Some(f) { f.close() })
  let prior = store.read(tx => {
    reservation(tx, {
      verb: "inspect",
      name: c.name,
      port_base: None,
      keep_home: false,
      dry_run: false,
      confirm: None,
    })
  })
  guard prior is Some(r) &&
    r.state == "active" &&
    r.pending == "" &&
    r.system(c.name, "probe") is ("busy" | "idle") else {
    return account_error(
      "Development tools require a verified active standard account.",
    )
  }
  let (old, templates, sources, cursor) = store.read(tx => {
    (
      development(tx, c.name),
      catalog(tx, true),
      catalog(tx, false),
      tx.cursor(),
    )
  })
  let inspect = c.verb == "inspect"
  let desired : @core.Selection = if inspect {
    old.desired
  } else if c.templates is ["none"] {
    { templates: ["none"], proxy: false, }
  } else {
    guard @core.compose(c.templates[:].to_owned()) is Ok(names) else {
      fail("invalid selection")
    }
    { templates: FixedArray::from_array(names), proxy: c.proxy, }
  }
  let pins = []
  for t in desired.templates {
    if t == "none" {
      continue
    }
    guard templates.get(t) is Some(row) else {
      return dev_error("Unknown template " + t)
    }
    let values : Array[String] = @json.from_json(row)
    pins.append(values)
  }
  let packages : Array[@core.Package] = []
  match @core.compose(pins) {
    Err(reason) => return dev_error(reason)
    Ok(tools) =>
      for pin in tools {
        packages.push(
          match sources.get(pin) {
            Some(spec) => @json.from_json(spec)
            None => { pin, sha256: "", bytes: 0, cents: 0, url: "", }
          },
        )
      }
  }
  let fix = "Run dockhand dev inspect " +
    c.name +
    ". Check permissions, the source, cache and proxy. After repair review " +
    desired.apply_line(c.name) +
    " with a fresh download allowance if needed."
  guard r.dev_run(c.name, packages, desired.proxy, None) is Some(seen) else {
    return dev_error(
      "Cannot probe as the account. Check Python and sudo.",
      fix~,
    )
  }
  let (plan, downloads, blocked) = seen.plan(packages, c.download)
  let changed = old.active != desired ||
    old.desired != desired ||
    seen.state != "active" ||
    (old.result is Null && old.revision > 0L)
  let fields : Map[String, Json] = {
    "dev": Json::string(c.verb),
    "name": Json::string(c.name),
    "uid": ToJson::to_json(r.uid()),
    "revision": ToJson::to_json(old.revision),
    "desired": ToJson::to_json(desired),
    "active": ToJson::to_json(old.active),
    "plan": plan,
    "proxy_port": ToJson::to_json(if desired.proxy { r.base + 98 } else { 0 }),
    "permission": "standard",
    "handoff": "The holder handles Codex login, personal proxy startup and keys through optokens. Never pass credentials to dev.",
    "changed": Json::boolean(changed),
  }
  if changed {
    fields["undo"] = Json::string(old.active.apply_line(c.name))
  }
  if inspect {
    fields["last"] = old.result
    fields["cursor"] = Json::string(cursor)
    return report(Json::object(fields))
  }
  let effect = Json::object(fields)
  if c.dry_run {
    return report(effect)
  }
  if blocked != "" {
    return dev_error(
      "Blocked step: " + blocked,
      fix="Run " +
        c.line() +
        " --dry-run and check each next step in dockhand dev --help.",
    )
  }
  let request = @core.Request::Dev({ ..c, confirm: None, })
  let answer = reviewed(
    store,
    caller,
    request,
    c.confirm,
    c.line(),
    _ => effect.stringify(),
    tx => {
      if changed {
        tx.execute(
          "INSERT INTO development VALUES(?,1,?,?,'null') ON CONFLICT(name) DO UPDATE SET revision=revision+1,desired=excluded.desired,result='null'",
          [
            Text(c.name),
            Text(ToJson::to_json(desired).stringify()),
            Text(ToJson::to_json(old.active).stringify()),
          ],
        )
        tx.change(
          kind="dev_plan",
          id=c.name,
          from=Some(ToJson::to_json(old.desired)),
          to=Some(ToJson::to_json(desired)),
        )
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run=false,
    direct=!changed,
  )
  guard changed && c.confirm is Some(_) && answer is Report(..) else {
    return answer
  }
  let result = r.dev_run(c.name, packages, desired.proxy, Some(downloads))
  let ok = result is Some({ state: "active", .. })
  let after = if ok { desired } else { old.active }
  let last : Json = match result {
    Some(observed) => ToJson::to_json(observed)
    None => { "state": "runner_failed" }
  }
  fields["last"] = last
  fields["active"] = ToJson::to_json(after)
  fields["revision"] = ToJson::to_json(old.revision + 2L)
  store.write(dry_run=false, tx => {
    tx.execute(
      "UPDATE development SET revision=revision+1,active=?,result=? WHERE name=?",
      [
        Text(ToJson::to_json(after).stringify()),
        Text(last.stringify()),
        Text(c.name),
      ],
    )
    tx.change(
      kind="dev_result",
      id=c.name,
      from=Some(ToJson::to_json(old.active)),
      to=Some(ToJson::to_json(after)),
    )
    record(tx, caller, request, effect)
  })
  |> ignore
  if ok {
    return report(effect)
  }
  let failures = match result {
    None => "runner_failed"
    Some(view) => {
      let steps = view.rows
        .iter()
        .filter(row => row.step != "ready")
        .map(row => row.pin + " " + row.step)
        .collect()
      if steps.is_empty() {
        view.state
      } else {
        steps.join(", ")
      }
    }
  }
  dev_error("Incomplete installation: " + failures, fix~)
}

///|
priv struct Development {
  revision : Int64
  desired : @core.Selection
  active : @core.Selection
  result : Json
}

///|
fn development(tx : @db.Tx, name : String) -> Development raise {
  if tx.query(
      "SELECT revision,desired,active,result FROM development WHERE name=?",
      [Text(name)],
    )
    is [row] {
    return {
      revision: row.int64(0),
      desired: @json.from_json(@json.parse(row.text(1))),
      active: @json.from_json(@json.parse(row.text(2))),
      result: @json.parse(row.text(3)),
    }
  }
  let empty : @core.Selection = { templates: ["none"], proxy: false, }
  { revision: 0L, desired: empty, active: empty, result: Json::null(), }
}
