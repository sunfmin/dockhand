///|
fn incidents(tx : @db.Tx, id : String?) -> Array[Json] raise {
  let key = id.unwrap_or("")
  tx
  .query(
    "SELECT id,object,action,opened,resolved,job,reason FROM incidents WHERE ?='' OR id=? ORDER BY id DESC",
    [Text(key), Text(key)],
  )
  .map(row => {
    let event : Json = {
      "id": Json::string(row.int64(0).to_string()),
      "object": Json::string(row.text(1)),
      "action": Json::string(row.text(2)),
      "opened": Json::number(row.int64(3).to_double()),
      "resolved": if row.is_null(4) {
        Json::null()
      } else {
        Json::number(row.int64(4).to_double())
      },
      "job": Json::string(row.int64(5).to_string()),
      "reason": Json::string(row.text(6)),
    }
    event
  })
}

///|
fn report(json : Json) -> @core.Answer {
  Report(report=json.stringify())
}

///|
fn history(tx : @db.Tx, id : String?) -> @core.Answer raise {
  let rows = incidents(tx, id)
  if id is Some(_) && rows.is_empty() {
    return @core.Answer::usage("Unknown incident. Run dockhand incidents.")
  }
  report({ "incidents": Json::array(rows), "cursor": Json::string(tx.cursor()) })
}

///|
/// Leave the incident open until a fresh observation succeeds. Include
/// the last job in review so an old plan cannot authorize another retry.
fn recover(
  store : @db.Store,
  caller : @core.Caller,
  id : String,
  confirm : String?,
  dry_run : Bool,
) -> @core.Answer raise {
  let request = @core.Request::Service(
    verb="recover",
    id=Some(id),
    confirm=None,
    dry_run=false,
  )
  fn decision(tx : @db.Tx) -> Json raise {
    let fields : Map[String, Json] = {
      "service": "recover",
      "policy": "approval",
      "incident": Json::string(id),
      "changed": false,
    }
    let rows = tx.query(
      (
        #|SELECT s.object,s.action,s.job FROM incidents i JOIN schedule s USING(object,action)
        #|WHERE i.id=? AND i.resolved IS NULL AND s.result!='verifying'
      ),
      [Text(id)],
    )
    if rows is [row] {
      fields["changed"] = true
      fields["object"] = Json::string(row.text(0))
      fields["action"] = Json::string(row.text(1))
      fields["previous_job"] = Json::string(row.int64(2).to_string())
      fields["undo"] = Json::null()
      fields["irreversible"] = "One new check is authorized and its evidence is retained."
    }
    Json::object(fields)
  }
  if store.read(tx => incidents(tx, Some(id))).is_empty() {
    return @core.Answer::usage("Unknown incident. Run dockhand incidents.")
  }
  reviewed(
    store,
    caller,
    request,
    confirm,
    "dockhand service recover \{id}",
    tx => decision(tx).stringify(),
    tx => {
      let effect = decision(tx)
      if effect is { "changed": True, .. } {
        if !dry_run && confirm is None {
          return @core.Answer::refuse(
            PlanChanged,
            "Incident changed.",
            "Run dockhand incidents and review again.",
          )
        }
        tx.execute(
          "UPDATE schedule SET result='verifying',due=0 WHERE (object,action)=(SELECT object,action FROM incidents WHERE id=?)",
          [Text(id)],
        )
        // Supersede any in-flight patrol that started before the repair.
        tx.execute(
          "UPDATE schedule SET due=0,probe_due=0,job=NULL WHERE object='network'",
          [],
        )
        tx.change(kind="recovery", id~, from=None, to=Some(effect))
      }
      record(tx, caller, request, effect)
      report(effect)
    },
    dry_run~,
    direct=store.read(decision) is { "changed": False, .. },
  )
}
