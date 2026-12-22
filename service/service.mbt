///|
/// Simultaneous first opens can contend while switching to WAL, before
/// the runtime's migration lock. Retry only opening, never the command.
async fn open_store(
  db : String,
  reading~ : Bool = false,
) -> @db.Store raise @db.StoreError {
  for delay = 10; ; delay = delay * 2 {
    try {
      if reading &&
        @db.open_current(db, known=@core.migrations.length()) is Some(store) {
        return store
      }
      return @db.open(
        db,
        migrations=@core.migrations,
        tables=@jobs.tables +
          @operators.tables +
          "CREATE INDEX IF NOT EXISTS runnable ON jobs(status,lease_until);",
      )
    } catch {
      Failed(reason) if reason.contains("database is locked") && delay <= 640 =>
        @async.sleep(delay)
      error => raise error
    }
  }
}

///|
/// Authorize the actual request, including for calls routed via another path.
/// Local dependency checks do not need an initialized store.
async fn answered(
  version~ : String,
  request : @core.Request,
  caller~ : @core.Caller,
  db~ : String,
  events~ : @stream.Events = @stream.Events::discard(),
) -> @core.Answer {
  if caller.refusal(request) is Some(refusal) {
    return denied(refusal, request)
  }
  if @core.validate(request) is Some(error) {
    return error
  }
  try {
    match request {
      Verify(archive~) | Restore(archive~, ..) => {
        let (snapshot, key) = match checked_archive(archive) {
          Err(answer) => return answer
          Ok(pair) => pair
        }
        guard request is Restore(host~, confirm~, dry_run~, ..) else {
          let fields : Json = {
            "verified": true,
            "schema": ToJson::to_json(snapshot.schema),
            "duties": Json::string(snapshot.duties),
            "revision": ToJson::to_json(snapshot.revision),
            "cursor": ToJson::to_json(snapshot.cursor),
          }
          return Report(report=fields.stringify())
        }
        let store = open_store(db)
        defer store.close()
        return manage(
          store,
          caller,
          {
            host,
            duties: snapshot.duties,
            reason: "rollback",
            revision: None,
            confirm,
            dry_run,
          },
          restore=Some((archive, key)),
        )
      }
      Mac(verb~, name~, confirm~, dry_run~) =>
        return mac(verb, name.unwrap_or(""), confirm, dry_run, caller, db)
      Legacy => return legacy_check(db, version)
      Mapping(verb="import", dry_run=true, ..) => {
        guard @db.open_current(db, known=@core.migrations.length())
          is Some(store) else {
          return @core.Answer::refuse(
            PlanChanged,
            "Import requires a current account store.",
            "Run dockhand legacy. Review scheduler installation or upgrade before import.",
          )
        }
        defer store.close()
        return mapping(store, caller, db, request)
      }
      Report => return machine_report(caller, db, version)
      Doctor => return doctor()
      Diagnose(peer~, side~, relay_port~) =>
        return @network.diagnose(collect_host(peer, side, relay_port).0)
      Plan(paths~) => return @network.plan(paths)
      Replay(observations~) => return @network.replay(observations)
      _ => ()
    }
    let store = open_store(db, reading=request is Backup(..))
    defer store.close()
    match request {
      Mac(..)
      | Verify(..)
      | Restore(..)
      | Legacy
      | Report
      | Doctor
      | Diagnose(..)
      | Replay(..)
      | Plan(..) => abort("handled before opening the store")
      RelayHost(h) => relay_host(store, caller, db, h)
      Relay(verb~, route~, confirm~, dry_run~) =>
        relay(store, caller, db, verb, route, confirm, dry_run)
      Throughput(node~, key~, confirm~, dry_run~) =>
        throughput(store, caller, node, key, confirm, dry_run)
      History(q) => store.read(tx => measurements(tx, q))
      Mapping(..) => mapping(store, caller, db, request)
      Migrate(c) => migrate(store, caller, db, c)
      Dev(c) => dev(store, caller, db, c)
      Account(c) => account(store, caller, db, c)
      Rex(verb~, force~, confirm~, dry_run~) =>
        rex(store, caller, db, verb, force, confirm, dry_run)
      Incidents(id~) => store.read(tx => history(tx, id))
      Service(verb="check", id=Some(object), ..) =>
        report({
          "service": Json::string(object),
          "result": Json::string(health(object)),
        })
      Service(verb="run", ..) =>
        if caller == @core.here {
          supervise(store, db)
        } else {
          denied(RoleNeeded, request)
        }
      Service(verb="recover", id=Some(id), confirm~, dry_run~) =>
        recover(store, caller, id, confirm, dry_run)
      Service(verb~, confirm~, dry_run~, ..) =>
        lifecycle(store, caller, db, verb, confirm, dry_run)
      Inventory(host~) => inventory(store, host)
      Environment(user~) => environment(store, user)
      Manage(change) => manage(store, caller, change)
      Changes(since~, follow=true, change_kind~, limit~) =>
        follow(store, caller, since, events, change_kind, limit)
      Changes(since~, follow=false, change_kind~, limit~) => {
        let (changes, cursor) = page(store, since, change_kind, limit)
        Changes(
          changes=FixedArray::from_array(
            changes.map(change => change.stringify()),
          ),
          cursor~,
        )
      }
      Db(Export) => snapshot(store)
      Backup(host~, rollback~) => backup(store, host, rollback)
      Preflight(key~, confirm~, dry_run~) =>
        queued(store, caller, key, confirm, dry_run, db)
      Job(verb) => job(store, caller, verb, events, db)
      Operator(verb) => operator(store, verb, caller)
    }
  } catch {
    error => refused(error, db)
  }
}

///|
/// A full page resumes from its last emitted change. At the end advance
/// through skipped kinds too, so a filtered follower can idle.
fn page(
  store : @db.Store,
  since : String?,
  kind : String?,
  limit : Int32,
) -> (Array[Json], String) raise @db.StoreError {
  let (all, cursor) = store.changes(since)
  let rows = []
  for change in all {
    if change is Object(fields) &&
      fields.get("cursor") is Some(String(next)) &&
      (kind is None || fields.get("kind") == Some(@core.optional_json(kind))) {
      rows.push(change)
      if rows.length() == limit {
        return (rows, next)
      }
    }
  }
  (rows, cursor)
}

///|
/// How often `changes --follow` reads the store again, in milliseconds.
const POLL : Int32 = 20

///|
/// `changes --follow`: each change after `since` emitted, `{"event":
/// <change>}`, as its write commits, the store read again every `POLL` ms,
/// until the stream's reader is gone.
async fn follow(
  store : @db.Store,
  caller : @core.Caller,
  since : String?,
  events : @stream.Events,
  change_kind : String?,
  limit : Int32,
) -> @core.Answer raise @db.StoreError {
  let mut since = since
  for ;; {
    let (changes, cursor) = page(store, since, change_kind, limit)
    if revoked(store, caller) is Some(answer) {
      return answer
    }
    for change in changes {
      events.emit(change) catch {
        Closed => return closed()
      }
    }
    since = Some(cursor)
    if changes.is_empty() {
      @async.sleep(POLL)
    }
  }
}

///|
/// Answers every command, the one function the binary carries a `Request`
/// to, as `answered` does; then a write, or a read that reveals, is one row
/// of the audit, answered or refused.
pub async fn handle(
  version~ : String = "",
  request : @core.Request,
  caller~ : @core.Caller,
  db~ : String,
  events~ : @stream.Events = @stream.Events::discard(),
) -> @core.Answer {
  let answer = answered(request, caller~, db~, events~, version~)
  // A rejected archive is an input failure, before any store operation.
  // Even opening a destination for audit would create or migrate it.
  if request is Restore(..) &&
    answer is Refused(faults=[{ code, .. }, ..], ..) &&
    code
    is (BadInput | BadCredential | UnknownKind | UnknownVersion | UnknownField) {
    return answer
  }
  if answer is (Refused(..) | Planned(..) | Credentials(..)) {
    audit(db, caller, request, answer)
  }
  answer
}

///|
/// Appends the call of `request` by `caller`, answered `answer`, to the
/// audit of the store at `db` when the request is a write or reveals: its
/// outcome `answered`, or its refusal's code. A store that cannot be opened
/// keeps no row, and the call was refused for it.
async fn audit(
  db : String,
  caller : @core.Caller,
  request : @core.Request,
  answer : @core.Answer,
) -> Unit {
  guard request.needs_audit() else { return }
  let outcome = match answer {
    Refused(faults~, ..) if faults.length() > 0 =>
      @help.Table::code(faults[0].code)
    _ => "answered"
  }
  try {
    let store = open_store(db)
    defer store.close()
    @operators.audit(
      store,
      who=caller.who(),
      request=Json::object(
        summary(
          request,
          match answer {
            Planned(plan_id~, ..) => Some(plan_id)
            _ => None
          },
        ),
      ),
      outcome~,
    )
  } catch {
    _ =>
      @stdio.stderr.write(b"{\"error\":\"audit unavailable\"}\n") catch {
        _ => ()
      }
  }
}

///|
/// The answer refusing for `error`, the store at `db`.
fn refused(error : Error, db : String) -> @core.Answer {
  match error {
    @operators.Bad(why) =>
      @core.Answer::refuse(
        BadCredential,
        "the credential is refused: \{why}",
        "ask an owner for a new one",
      )
    @operators.NoPlan(why) =>
      @core.Answer::refuse(
        NoPlan,
        why,
        "run the command without `--confirm` for its plan, then confirm the id it answers",
      )
    @operators.PlanUsed =>
      @core.Answer::refuse(
        PlanUsed,
        "the plan was confirmed before: a plan runs once",
        "run the command without `--confirm` for a new plan",
      )
    @operators.PlanExpired =>
      @core.Answer::refuse(
        PlanExpired,
        "the plan is past its time",
        "run the command without `--confirm` for a new plan",
      )
    @operators.PlanChanged(plan) =>
      @core.Answer::refuse(
        PlanChanged,
        "what the command would do is no longer its plan: now it \{plan}",
        "run it without `--confirm` for the new plan, read it, then confirm that",
      )
    @jobs.NoJob(id) =>
      @core.Answer::refuse(
        NoJob,
        "no job has the id `\{id}`",
        "run `\{@core.binary} job list` for the jobs there are",
      )
    @jobs.NotLost(id~, status~) =>
      @core.Answer::refuse(
        NotLost,
        "the job `\{id}` is \{status}, not lost",
        "resume only a lost job; `\{@core.binary} job wait \{id}` waits for this one",
      )
    @jobs.Unspawned(program~, why~) =>
      @core.Answer::refuse(
        NoRunner,
        "the job's runner cannot be spawned: `\{program}`, which spawns it, cannot be run: \{why}; the job is canceled",
        "put `\{program}` on PATH, then run the canceled job's command again, without `--confirm` for a new plan",
      )
    @db.Newer(version~, known~) =>
      @core.Answer::refuse(
        StoreNewer,
        "the store `\{db}` is at version \{version}; this `\{@core.binary}` knows up to \{known}",
        "upgrade `\{@core.binary}`: an older one never writes it",
      )
    @db.Expired(since~) =>
      @core.Answer::refuse(
        CursorExpired,
        "the changes after the cursor `\{since}` are no longer kept",
        "read the store whole again, then follow on from the cursor it answers",
      )
    @db.NotACursor(since) =>
      @core.Answer::usage(
        "`\{since}` is not a cursor `\{@core.binary}` handed out",
      )
    @db.Failed(why) =>
      @core.Answer::refuse(
        BadStore,
        "the store `\{db}` cannot be opened, read or written: \{why}",
        "check its directory is writable, or point `--db` at another file",
      )
    error =>
      @core.Answer::refuse(
        BadStore,
        "the store `\{db}` cannot be read or written: \{error}",
        "check its directory is writable, or point `--db` at another file",
      )
  }
}

///|
/// The command `request` names, with its verb: `operator revoke`.
fn named(request : @core.Request) -> String {
  match ToJson::to_json(request) {
    Object(fields) =>
      match (fields.get("command"), fields.get("verb")) {
        (Some(String(command)), Some(String(verb))) => "\{command} \{verb}"
        (Some(String(command)), _) => command
        _ => "it"
      }
    _ => "it"
  }
}

///|
/// The answer refusing `request` to a caller who may not run it.
fn denied(refusal : @core.Refusal, request : @core.Request) -> @core.Answer {
  let named = named(request)
  match refusal {
    RoleNeeded =>
      @core.Answer::refuse(
        RoleNeeded,
        "the caller's role does not admit `\{@core.binary} \{named}`, which takes `\{@help.Table::code(request.contract().role)}`",
        "ask an owner for a credential of that role, and send it through optokens",
      )
    _ => uncredentialed(refusal, "\{@core.binary} \{named}")
  }
}

///|
/// Answers `operator <verb>` from the store, for `caller`, whose plans a
/// revoke records and confirms.
fn operator(
  store : @db.Store,
  verb : @core.OperatorVerb,
  caller : @core.Caller,
) -> @core.Answer raise {
  match verb {
    Issue(operator~, ..) if operator == @core.here.who() =>
      @core.Answer::usage(
        "`--operator` names a person, and not `\{@core.here.who()}`, a local run's caller",
      )
    Issue(operator~, role~, contact~, grant~, dry_run~) => {
      let grant = { ..grant, duties: @core.canonical(grant.duties), }
      store.write(dry_run~, tx => {
        let request = @core.Request::Operator(verb)
        if !current(tx, caller) {
          return denied(RoleNeeded, request)
        }
        if @operators.live(tx, operator~).get(0) is Some(held) {
          if held.role != @help.Table::code(role) ||
            held.contact != contact ||
            scope(tx, held.id) != grant {
            return @core.Answer::refuse(
              CredentialExists,
              "A different credential is live.",
              "Run dockhand operator revoke --operator \{operator} and review its plan first.",
            )
          }
          record(
            tx,
            caller,
            request,
            effect_of(operator, held.id, held.id, "unchanged"),
          )
          return @core.Answer::Existing(operator~, role~, credential=held.id)
        }
        let (credential, token) = @operators.issue(
          tx,
          operator~,
          role=@help.Table::code(role),
          contact~,
        )
        tx.execute("INSERT INTO grants VALUES (?,?,?,?)", [
          Text(credential.id),
          Text(grant.host),
          Text(grant.duties),
          Text(grant.peer),
        ])
        guard scope(tx, credential.id) == grant &&
          @operators.live(tx, operator~) is [_] else {
          fail("credential verification failed")
        }
        record(
          tx,
          caller,
          request,
          effect_of(operator, "", credential.id, "revoke by credential ID"),
        )
        @core.Answer::Issued(
          operator~,
          role~,
          credential=credential.id,
          token=if dry_run { None } else { Some(token) },
        )
      }).0
    }
    List(reveal~) =>
      store.read(tx => {
        let listed : Array[@core.Listed] = []
        for held in @operators.live(tx) {
          if @core.Role::parse(held.role) is Some(role) {
            listed.push({
              credential: held.id,
              operator: held.operator,
              role,
              grant: if caller is Operator(role=Owner, ..) {
                scope(tx, held.id)
              } else {
                @core.unscoped
              },
              contact: @core.Personal::new(held.contact).reveal(reveal),
              issued: held.issued,
            })
          }
        }
        @core.Answer::Credentials(credentials=FixedArray::from_array(listed))
      })
    Revoke(operator~, credential~, confirm~, dry_run~) => {
      let request = @core.Request::Operator(
        Revoke(operator~, credential~, confirm=None, dry_run=false),
      )
      let one = match credential {
        Some(id) => " --credential \{id}"
        None => ""
      }
      reviewed(
        store,
        caller,
        request,
        confirm,
        "\{@core.binary} operator revoke --operator \{operator}\{one}",
        dry_run~,
        tx => revoking(ending(tx, operator, credential), operator),
        tx => {
          let held = ending(tx, operator, credential)
          @operators.revoke(tx, held)
          guard ending(tx, operator, credential).is_empty() else {
            fail("revocation verification failed")
          }
          record(
            tx,
            caller,
            request,
            effect_of(
              operator,
              held.map(c => c.id).join(","),
              "",
              "irreversible, issue a new credential",
            ),
          )
          @core.Answer::Revoked(
            changed=!held.is_empty(),
            credentials=held.length(),
          )
        },
      )
    }
  }
}

///|
/// The live credentials `operator revoke` ends: every one of `operator`, or
/// the one `credential` names.
fn ending(
  tx : @db.Tx,
  operator : String,
  credential : String?,
) -> Array[@operators.Credential] raise {
  @operators.live(tx, operator~).filter(held => {
    credential is None || credential == Some(held.id)
  })
}

///|
/// What a revoke ending `credentials` of `operator` does, in words, each
/// by its id: its plan, which must still hold when it is confirmed.
fn revoking(
  credentials : Array[@operators.Credential],
  operator : String,
) -> String {
  let ids = credentials.map(held => "`\{held.id}`").join(", ")
  match credentials.length() {
    0 => "ends no credential of `\{operator}`: none is live"
    1 => "ends 1 credential of `\{operator}`: \{ids}"
    n => "ends \{n} credentials of `\{operator}`: \{ids}"
  }
}

///|
/// Read the high water mark from the same snapshot as the exported rows.
/// The runtime prunes an old prefix before appending a new row.
fn snapshot(store : @db.Store) -> @core.Answer raise {
  let dump = store.dump()
  guard dump is Object(fields) &&
    fields.get("tables") is Some(Object(tables)) &&
    tables.get("changes") is Some(Array(rows)) else {
    fail("missing changes")
  }
  let mut cursor = 0L
  for row in rows {
    if row is Object(change) &&
      change.get("cursor") is Some(Number(n, ..)) &&
      n.to_int64() > cursor {
      cursor = n.to_int64()
    }
  }
  fields["cursor"] = Json::string(cursor.to_string())
  Exported(store=dump.stringify())
}

///|
/// Reserve a new key, queue row and audit entry together. Retrying a
/// committed key can wake a runner lost between commit and spawn.
async fn queued(
  store : @db.Store,
  caller : @core.Caller,
  key : String,
  confirm : String?,
  dry_run : Bool,
  db : String,
) -> @core.Answer {
  let request = @core.Request::Preflight(key~, confirm=None, dry_run=false)
  fn existing(tx : @db.Tx) -> String? raise {
    match
      tx.query("SELECT job FROM preflight WHERE request_key=?", [Text(key)]) {
      [row] => Some(row.int64(0).to_string())
      _ => None
    }
  }
  fn apply(tx : @db.Tx) -> @core.Answer raise {
    if existing(tx) is Some(job) {
      record(tx, caller, request, effect_of(key, job, job, "unchanged"))
      return Queued(job~, changed=false)
    }
    if installed(tx).pending == "upgrade" {
      return unavailable(
        "Service upgrade in progress. Retry preflight after it completes.",
      )
    }
    let id = @jobs.enqueue(tx, ToJson::to_json(request))
    tx.execute("INSERT INTO preflight(request_key,job) VALUES (?,?)", [
      Text(key),
      Int64(id),
    ])
    let job = id.to_string()
    tx.change(
      kind="preflight",
      id=key,
      from=None,
      to=Some({ "job": Json::string(job) }),
    )
    guard existing(tx) == Some(job) else { fail("job verification failed") }
    record(
      tx,
      caller,
      request,
      effect_of(key, "", job, "irreversible, history retained"),
    )
    Queued(job~, changed=true)
  }
  let answer = reviewed(
    store,
    caller,
    request,
    confirm,
    "dockhand preflight \{key}",
    tx => {
      match existing(tx) {
        Some(job) => "reuse job \{job}"
        None => "queue checks for \{key}, retaining job history permanently"
      }
    },
    apply,
    dry_run~,
    direct=store.read(existing) is Some(_),
  )
  if !dry_run &&
    answer is Queued(job~, changed~) &&
    (changed || @jobs.state(store, job).status is ("queued" | "lost")) {
    spawn(store, job, db)
  }
  answer
}

///|
/// Spawns the runner of the job `id`, detached: this binary, `job run <id>`
/// on the store at `db`, the same whether the CLI or `serve` spawns it.
/// When it cannot be spawned, cancels the job, so no runner spawned later
/// runs it unasked, and frees its preflight key for the command run again.
async fn spawn(store : @db.Store, id : String, db : String) -> Unit {
  @jobs.spawn(@env.args()[0], ["job", "run", id, "--db", db]) catch {
    @jobs.Unspawned(_) as error => {
      store.write(dry_run=false, tx => {
        let (state, _) = @jobs.snapshot(tx, id)
        if @jobs.transition(tx, state, false).status == "canceled" &&
          tx.query("SELECT request_key FROM preflight WHERE job=?", [Text(id)])
          is [row] {
          tx.execute("DELETE FROM preflight WHERE job=?", [Text(id)])
          tx.change(
            kind="preflight",
            id=row.text(0),
            from=Some({ "job": Json::string(id) }),
            to=None,
          )
        }
      })
      |> ignore
      raise error
    }
    error => raise error
  }
}

///|
/// Answers `job <verb>`.
async fn job(
  store : @db.Store,
  caller : @core.Caller,
  verb : @core.JobVerb,
  events : @stream.Events,
  db : String,
) -> @core.Answer {
  match verb {
    List =>
      Jobs(
        jobs=FixedArray::from_array(
          @jobs.list(store).map(job => ToJson::to_json(job).stringify()),
        ),
      )
    Show(id~) => stated(@jobs.state(store, id))
    Cancel(id~, confirm~, dry_run~) =>
      transition(store, caller, id, false, confirm, dry_run, db)
    Resume(id~, confirm~, dry_run~) =>
      transition(store, caller, id, true, confirm, dry_run, db)
    Wait(id~, timeout~) =>
      watch(store, caller, id, @stream.Events::discard(), timeout)
    Follow(id~) => watch(store, caller, id, events, None)
  }
}

///|
/// Show the intended transition without spawning on preview. A retry
/// after the target state was reached has no work left.
async fn transition(
  store : @db.Store,
  caller : @core.Caller,
  id : String,
  restart : Bool,
  confirm : String?,
  dry_run : Bool,
  db : String,
) -> @core.Answer {
  let before = @jobs.state(store, id)
  let request = @core.Request::Job(
    if restart {
      Resume(id~, confirm=None, dry_run=false)
    } else {
      Cancel(id~, confirm=None, dry_run=false)
    },
  )
  let target = if restart { "queued" } else { "canceled" }
  let reason = if restart {
    "The runner can start immediately."
  } else {
    "Canceled work cannot resume."
  }
  fn apply(tx : @db.Tx) -> @core.Answer raise {
    let (state, _) = @jobs.snapshot(tx, id)
    let changed = @jobs.would_change(state, restart)
    if changed && !dry_run && confirm is None {
      return @core.Answer::refuse(
        PlanChanged,
        "Job state changed.",
        "Review the job again.",
      )
    }
    let after = @jobs.transition(tx, state, restart)
    record(
      tx,
      caller,
      request,
      effect_of(
        id,
        state.status,
        after.status,
        if changed {
          reason
        } else {
          "unchanged"
        },
      ),
    )
    guard ToJson::to_json(after) is Object(fields) else { fail("job state") }
    fields["changed"] = Json::boolean(changed)
    if changed {
      fields["undo"] = Json::null()
      fields["irreversible"] = Json::string(reason)
    }
    JobState(state=Json::object(fields).stringify())
  }
  let result = reviewed(
    store,
    caller,
    request,
    confirm,
    "dockhand \{named(request)} \{id}",
    tx => {
      let (_, snapshot) = @jobs.snapshot(tx, id)
      "job \{id} from \{snapshot} to \{target}. \{reason}"
    },
    apply,
    dry_run~,
    direct=!@jobs.would_change(before, restart),
  )
  if restart && !dry_run && confirm is Some(_) && result is JobState(..) {
    spawn(store, id, db)
  }
  result
}

///|
/// The answer of a job's state.
fn stated(state : @jobs.State) -> @core.Answer {
  JobState(state=ToJson::to_json(state).stringify())
}

///|
/// The answer of the job `state` once it has one: its command's own when
/// done, a refusal when canceled or failed; else its state, a lost one's
/// among them.
fn ended(state : @jobs.State) -> @core.Answer? raise {
  match (state.status, state.answer) {
    ("done", Some(answer)) => Some(@json.from_json(answer))
    ("canceled", _) =>
      Some(
        @core.Answer::refuse(
          Canceled,
          "the job `\{state.id}` was canceled",
          "run its command again to run it",
        ),
      )
    ("failed", _) =>
      Some(
        @core.Answer::refuse(
          JobFailed,
          "the job `\{state.id}` failed: \{state.why.unwrap_or("")}",
          "run its command again",
        ),
      )
    ("lost", _) => Some(stated(state))
    _ => None
  }
}

///|
/// `job wait` and `job follow`: each event of the job emitted on `events` as
/// its runner keeps it, then its answer once it has one, or its state once
/// it is lost; past `timeout` seconds, its state, `timed_out`.
async fn watch(
  store : @db.Store,
  caller : @core.Caller,
  id : String,
  events : @stream.Events,
  timeout : Int32?,
) -> @core.Answer {
  let mut after = 0L
  let mut waited = 0
  for ;; {
    // Its state before its events: once it has ended, they are all kept.
    let state = @jobs.state(store, id)
    let (kept, last) = @jobs.events(store, id, after)
    if revoked(store, caller) is Some(answer) {
      return answer
    }
    after = last
    for event in kept {
      events.emit(event) catch {
        Closed => return closed()
      }
    }
    if ended(state) is Some(answer) {
      return answer
    }
    if timeout is Some(seconds) && waited >= seconds * 1000 {
      return TimedOut(state=ToJson::to_json(state).stringify())
    }
    @async.sleep(POLL)
    waited += POLL
  }
}

///|
/// Runs jobs in this process, `job run [<id>]`: the job `id` when it is
/// queued or lost, then the next queued, until none is left or as many run
/// as may (`tide-cli help jobs`). Prints nothing: each job's answer is kept
/// in the store at `db`. Answers a refusal only when the store cannot be
/// opened.
pub async fn run(id : String?, db~ : String) -> @core.Answer? {
  try {
    let store = open_store(db)
    defer store.close()
    drain(store, id)
    None
  } catch {
    error => Some(refused(error, db))
  }
}

///|
/// Runs the job command `request` as the job `job`, each step checkpointed
/// in the store: its answer's JSON.
async fn perform(job : @jobs.Job, request : @core.Request) -> Json {
  let answer : @core.Answer = match request {
    Preflight(..) => preflight(job)
    Service(verb="check", id=Some(object), ..) => sample(job, object)
    _ => @core.Answer::usage("`\{@core.binary} job run` runs a job's command")
  }
  ToJson::to_json(answer)
}

///|
/// The answer of a stream whose reader is gone, which no one reads.
fn closed() -> @core.Answer {
  @core.Answer::refuse(
    Closed,
    "the stream's reader closed it before its answer",
    "read a stream to its last line, its answer",
  )
}

///|
/// Serves every command over HTTP on `listen` until sent SIGTERM: `POST` on
/// one of `paths`, the manual's, with a `Request` as its body, answered by
/// `handle` with the status its refusal derives, an authenticated caller. Once
/// it listens it prints `{"serving": "<url>"}` at once, unbuffered. It
/// answers only a refusal, when it cannot serve.
/// Each of `streams` is a stream's path: its events are written as they are
/// emitted, then its answer as the last line.
pub async fn serve(
  version~ : String,
  listen : String,
  paths~ : Array[String],
  streams~ : Array[String],
  db~ : String,
) -> @core.Answer? {
  let external = !local_url("http://" + listen)
  let binding = if external { node_at(listen, true) } else { Some("") }
  guard binding is Some(host) else { return Some(failed(NotLoopback(listen))) }
  resume_lost(db) catch {
    error => return Some(refused(error, db))
  }
  @serve.serve(
    listen,
    authenticated_bind=external,
    paths~,
    answer=(body, asked) => {
      let answer = match authenticated(body, asked, db, external) {
        Ok((request, caller)) => handle(request, caller~, db~, version~)
        Err(refused) => refused
      }
      replied(answer)
    },
    refused=refusal => replied(turned(refusal)),
    listening=url => {
      @serve.say(
        ToJson::to_json(
          @core.Answer::Serving(
            url=if external { url + "/" + host } else { url },
          ),
        ),
      )
    },
    max_file=@core.MAX_FILE,
    streams~,
    streamed=(body, asked, _, output) => {
      let events = @stream.Events::to(output)
      let answer = match authenticated(body, asked, db, external) {
        Ok((request, caller)) =>
          handle(request, caller~, db~, events~, version~)
        Err(refused) => refused
      }
      events.line(ToJson::to_json(answer)) catch {
        Closed => ()
      }
    },
  ) catch {
    error => return Some(failed(error))
  }
  None
}

///|
/// Sends `request` to the `serve` at `server`, its files with it, and
/// answers what that answered: the same JSON, and so the same exit code, as
/// a local run.
/// `bearer`, the caller's credential, goes with it when given.
pub async fn call(server : String, request : @core.Request) -> @core.Answer {
  guard endpoint(server) is Some(server) else {
    return failed(NotLoopback(server))
  }
  let answer = @serve.call(
    server,
    ToJson::to_json(request),
    max_file=@core.MAX_FILE,
    bearer?=bearer(),
  ) catch {
    error => return failed(error)
  }
  @json.from_json(answer) catch {
    error => unanswered(server, error)
  }
}

///|
/// Carries the stream command `request` to the `serve` at `server`: stdin
/// sent as it is read, each line the server answers printed as it arrives.
/// Answers the last, its answer, for the exit code; a refusal of its own
/// is printed here.
/// `bearer` goes with it as `call` sends it.
pub async fn call_stream(
  server : String,
  request : @core.Request,
) -> @core.Answer {
  guard endpoint(server) is Some(server) else {
    return said(failed(NotLoopback(server)))
  }
  let answer = @serve.call_stream(
    server,
    ToJson::to_json(request),
    @stdio.stdin,
    @stdio.stdout,
    bearer?=bearer(),
  ) catch {
    error => return said(failed(error))
  }
  guard answer is Some(answer) else { return closed() }
  @json.from_json(answer) catch {
    error => said(unanswered(server, error))
  }
}

///|
/// `answer`, printed as a stream's last line.
async fn said(answer : @core.Answer) -> @core.Answer {
  @serve.say(ToJson::to_json(answer))
  answer
}

///|
/// The request `body` holds and who asked for it, as the authenticator
/// reads what it `asked`:
/// the operator whose credential it sent,
/// verified against the store at `db`, so one ended on any server sharing
/// it is refused here; else the refusal.
/// The audit keeps a refusal of a write.
/// The request decoder checks kind, version and fields before dispatch.
async fn authenticated(
  body : Json,
  asked : @serve.Asked,
  db : String,
  external : Bool,
) -> Result[(@core.Request, @core.Caller), @core.Answer] {
  let request = match @core.request(body) {
    Ok(request) => request
    Err(refused) => return Err(refused)
  }
  let caller : Result[@core.Caller, @core.Answer] = match asked.bearer {
    None => Err(uncredentialed(NoCredential, asked.path))
    Some(token) =>
      try {
        let store = open_store(db, reading=request is (Backup(..) | Verify(..)))
        defer store.close()
        Ok(
          operator_of(
            store,
            token,
            if external {
              Some(asked.remote)
            } else {
              None
            },
          ),
        )
      } catch {
        error => Err(refused(error, db))
      }
  }
  match caller {
    Ok(caller) => Ok((request, caller))
    Err(refused) => {
      audit(db, Anyone, request, refused)
      Err(refused)
    }
  }
}

///|
/// The operator whose credential `token` is, as the store holds it.
async fn operator_of(
  store : @db.Store,
  token : String,
  remote : String?,
) -> @core.Caller {
  let held = @operators.verify(store, token)
  guard @core.Role::parse(held.role) is Some(role) else {
    raise @operators.Bad("its role `\{held.role}` is no role of this tool's")
  }
  let grant = store.read(tx => scope(tx, held.id))
  let valid_peer = match remote {
    None => grant.peer == ""
    Some(addr) => grant.peer != "" && node_at(addr, false) == Some(grant.peer)
  }
  if !valid_peer || (role is (Admin | User) && grant.host == "") {
    raise @operators.Bad("reissue a scoped grant")
  }
  Operator(name=held.operator, role~, grant~, credential=held.id)
}

///|
/// The answer refusing `refusal` to a call of `what` that sent no
/// credential.
fn uncredentialed(refusal : @core.Refusal, what : String) -> @core.Answer {
  @core.Answer::refuse(
    refusal,
    "`\{what}` takes an operator's credential, and none was sent",
    "set DOCKHAND_OPERATOR_TOKEN in the dockhand optokens profile",
  )
}

///|
/// The answer refusing what `server` answered, which is not an answer.
fn unanswered(server : String, error : Error) -> @core.Answer {
  @core.Answer::refuse(
    NoServer,
    "`\{server}` answered what is not an answer: \{error}",
    "check `\{@core.binary} serve` runs there, and the URL",
  )
}

///|
/// `answer` as the server sends it: its status and its JSON.
fn replied(answer : @core.Answer) -> (Int32, Json) {
  (answer.status(), ToJson::to_json(answer))
}

///|
/// The answer refusing what the server refused itself.
fn turned(refusal : @serve.Refused) -> @core.Answer {
  match refusal {
    UnknownPath(path) =>
      @core.Answer::refuse(
        UnknownPath,
        "`\{path}` is not served",
        "run `\{@core.binary} help api` for the paths there are",
      )
    BadRequest(why) =>
      @core.Answer::refuse(
        BadRequest,
        why,
        "send the whole request as JSON, as `\{@core.binary} --server` does",
      )
    NotReady =>
      @core.Answer::refuse(
        NotReady,
        "the server is draining, sent SIGTERM",
        "send it to another server, or again once this one is back",
      )
    TooLarge(limit~) =>
      @core.Answer::refuse(
        TooLarge,
        "the body is past \{limit} bytes and the room beside them",
        "send a file of at most \{limit} bytes",
      )
  }
}

///|
/// The answer refusing for what `serve` or `call` refused.
fn failed(error : @serve.ServeError) -> @core.Answer {
  match error {
    NotLoopback(_) =>
      @core.Answer::refuse(
        NotLoopback,
        "Unverified endpoint. Use a pinned Tailscale URL or loopback.",
        "Listen on 127.0.0.1:0 and pass the printed loopback URL to --server.",
      )
    ListenFailed(listen~, why~) =>
      @core.Answer::refuse(
        ListenFailed,
        "cannot listen on `\{listen}`: \{why}",
        "give `--listen` a free port, or `127.0.0.1:0` for any",
      )
    NoServer(server~, why~) =>
      @core.Answer::refuse(
        NoServer,
        "cannot reach `\{server}`: \{why}",
        "check `\{@core.binary} serve` runs there, and the URL",
      )
    TooLarge(file~, limit~) =>
      @core.Answer::refuse(
        TooLarge,
        "`\{file}` is larger than \{limit} bytes",
        "send a file of at most \{limit} bytes",
      )
    NoFile(file~, why~) =>
      @core.Answer::usage("`\{file}` cannot be read: \{why}")
  }
}

///|
/// Queues again each job lost while no runner ran, and spawns its runner:
/// Fail startup if this store cannot be opened, or, once each is tried, if
/// a runner cannot be spawned.
async fn resume_lost(db : String) -> Unit {
  let store = open_store(db)
  defer store.close()
  let ids = @jobs.requeue_lost(store)
  let mut unspawned : Error? = None
  for id in ids {
    spawn(store, id, db) catch {
      @jobs.Unspawned(_) as error => unspawned = Some(error)
      error => raise error
    }
  }
  if unspawned is Some(error) {
    raise error
  }
}
