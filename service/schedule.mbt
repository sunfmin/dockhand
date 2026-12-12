///|
/// Only projected reason codes leave the local observer.
async fn health(object : String) -> String {
  if object == "rex" {
    return @network.rex_status(rex_status()).0
  }
  let view = match tailscale_status() {
    Err(reason) => return reason
    Ok(stdout) =>
      @discovery.status(
        source="system",
        at_ms=0L,
        exit_code=0,
        stdout~,
        stderr="",
      )
  }
  match view.observation.scope {
    Visible(_) if view.sightings.any(row => {
        row.is_self && row.presence is Online
      }) => "running"
    Visible(_) => "offline"
    LoggedOut => "logged_out"
    Denied => "denied"
    Invalid => "invalid"
    Unavailable => "unavailable"
  }
}

///|
fn check_request(object : String) -> @core.Request {
  Service(verb="check", id=Some(object), confirm=None, dry_run=false)
}

///|
fn checks(tx : @db.Tx) -> Array[Json] raise {
  tx
  .query(
    "SELECT object,action,failures,due,job,result FROM schedule ORDER BY action DESC,object",
    [],
  )
  .map(row => {
    let item : Json = {
      "object": Json::string(row.text(0)),
      "action": Json::string(row.text(1)),
      "failures": ToJson::to_json(row.int(2)),
      "due": Json::number(row.int64(3).to_double()),
      "job": if row.is_null(4) {
        Json::null()
      } else {
        Json::string(row.int64(4).to_string())
      },
      "result": Json::string(row.text(5)),
      "paused": Json::boolean(row.int(2) >= 3 && row.text(5) != "verifying"),
    }
    item
  })
}

///|
/// The write lock covers selecting due work and reserving its job.
/// Queued and lost work already has an identity. Jobs.run claims both.
fn schedule(tx : @db.Tx) -> Bool raise {
  if tx
    .query("SELECT 1 FROM daemon WHERE desired='running' AND pending=''", [])
    .is_empty() {
    return false
  }
  let now = @jobs.clock(tx)
  let due = tx.query(
    (
      #|SELECT object,action FROM schedule LEFT JOIN jobs ON jobs.id=schedule.job
      #|WHERE due<=? AND (failures<3 OR result='verifying')
      #|AND (job IS NULL OR status IN ('done','failed','canceled'))
      #|ORDER BY action DESC,object
    ),
    [Int64(now)],
  )
  for row in due {
    let object = row.text(0)
    let action = row.text(1)
    let job = @jobs.enqueue(tx, ToJson::to_json(check_request(object)))
    tx.execute("UPDATE schedule SET job=? WHERE object=? AND action=?", [
      Int64(job),
      Text(object),
      Text(action),
    ])
    tx.change(
      kind="scheduled",
      id=object + "/" + action,
      from=None,
      to=Some({ "job": Json::string(job.to_string()) }),
    )
  }
  !due.is_empty() || @jobs.ready(tx)
}

///|
/// A committed event is also the replay checkpoint if the process died
/// between recording the result and returning it to the jobs runtime.
async fn sample(job : @jobs.Job, object : String) -> @core.Answer {
  if @jobs.events(job.store, job.id, 0L).0 is [event, ..] {
    return report(event)
  }
  let (batch, result) = if object == "network" {
    (Some(patrol(job.store)), "sampled")
  } else {
    (None, health(object))
  }
  job.store.write(dry_run=false, tx => {
    let rows = tx.query(
      (
        #|SELECT failures,result,action FROM schedule JOIN jobs ON jobs.id=schedule.job
        #|WHERE object=? AND job=? AND runner=? AND status='running'
      ),
      [Text(object), Text(job.id), Int(@jobs.pid())],
    )
    guard rows is [row] else {
      return @core.Answer::usage("Check superseded. Read service status.")
    }
    let action = row.text(2)
    let now = @jobs.clock(tx)
    let n = @core.streak(row.int(0), result is ("running" | "sampled"))
    let due = match batch {
      Some(b) => {
        save_patrol(tx, job.id, b)
        b.at + 60000L
      }
      None if n == 3 => 0L
      None => now + (60000L << n)
    }
    tx.execute("UPDATE schedule SET failures=?,result=?,due=? WHERE job=?", [
      Int(n),
      Text(result),
      Int64(due),
      Text(job.id),
    ])
    let event : Json = {
      "policy": "lossless",
      "service": Json::string(object),
      "action": Json::string(action),
      "result": Json::string(result),
      "failures": ToJson::to_json(n),
      "due": Json::number(due.to_double()),
      "job": Json::string(job.id),
    }
    tx.execute("INSERT INTO job_events(job,event) VALUES(?,?)", [
      Text(job.id),
      Text(event.stringify()),
    ])
    tx.change(
      kind="check",
      id=object + "/" + action,
      from=Some(Json::string(row.text(1))),
      to=Some(event),
    )
    if n == 3 && row.int(0) < 3 {
      tx.execute(
        "INSERT INTO incidents(object,action,opened,job,reason) VALUES(?,?,?,?,?)",
        [Text(object), Text(action), Int64(now), Text(job.id), Text(result)],
      )
      let id = tx.query("SELECT last_insert_rowid()", [])[0]
        .int64(0)
        .to_string()
      tx.change(
        kind="incident",
        id~,
        from=None,
        to=Some(incidents(tx, Some(id))[0]),
      )
    } else if n == 0 && row.int(0) == 3 {
      let id = tx.query(
          "SELECT id FROM incidents WHERE object=? AND action=? AND resolved IS NULL",
          [Text(object), Text(action)],
        )[0]
        .int64(0)
        .to_string()
      let before = incidents(tx, Some(id))[0]
      tx.execute("UPDATE incidents SET resolved=? WHERE id=?", [
        Int64(now),
        Text(id),
      ])
      tx.change(
        kind="incident",
        id~,
        from=Some(before),
        to=Some(incidents(tx, Some(id))[0]),
      )
    }
    record(tx, @core.here, check_request(object), event)
    report(event)
  }).0
}

///|
/// The installed supervisor starts this local loop. Each pass can be
/// replaced by another process without sharing an in-memory timer.
async fn supervise(store : @db.Store, db : String) -> @core.Answer {
  if store.read(tx => {
      let current = installed(tx)
      current.desired != "running" && current.pending == ""
    }) {
    return @core.Answer::usage("Run dockhand service install or start first.")
  }
  @async.with_task_group(group => {
    group.spawn_bg(() => maintain(store, db))
    for ;; {
      if store.write(dry_run=false, schedule).0 {
        drain(store, None)
      }
      @async.sleep(1000)
    }
  })
  abort("scheduler stopped")
}

///|
async fn drain(store : @db.Store, id : String?) -> Unit {
  @jobs.run(store, id, pid=@jobs.pid(), (job, command) => {
    perform(job, @json.from_json(command))
  })
  |> ignore
}
