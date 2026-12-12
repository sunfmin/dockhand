///|
/// The projection is built inside the transaction holding the cursor.
/// A rollback uses exactly the same format as a new backup.
fn Key::archive(self : Key, tx : @db.Tx, state : Intent) -> String raise {
  let snapshot : @core.Snapshot = {
    kind: "dockhand.backup",
    version: @core.BACKUP_VERSION,
    schema: @core.migrations.length(),
    duties: state.duties,
    revision: state.revision,
    cursor: @json.from_json(Json::string(tx.cursor())),
  }
  let data = ToJson::to_json(snapshot)
  guard @core.snapshot_of(data) is Ok(_) else { fail("invalid enrollment") }
  guard @env.rand(16) is Some(iv) else { fail("no entropy") }
  let token = self.seal(
    @utf8.encode(data.stringify()),
    iv,
    @operators.now() / 1000L,
  )
  let envelope : Json = {
    "kind": Json::string(snapshot.kind),
    "version": ToJson::to_json(snapshot.version),
    "sealed": Json::string(token),
  }
  envelope.stringify()
}

///|
/// Apply the actual schema steps in isolation. Load the enrollment at its
/// source version under a placeholder identity. No archive SQL is executed.
fn stage(snapshot : @core.Snapshot) -> Unit raise {
  let temp = @sqlite.SqliteDriver::open(":memory:")
  defer temp.close()
  for i, step in @core.migrations {
    temp.exec_script(step)
    temp.exec_script("PRAGMA user_version = \{i+1}")
    if i + 1 == snapshot.schema {
      temp.execute(
        "INSERT INTO management(host,duties,revision) VALUES('local',?,?)",
        [Text(snapshot.duties), Int64(snapshot.revision)],
      )
      |> ignore
    }
  }
  guard temp.query("PRAGMA integrity_check", []) is [ok] &&
    ok.text(0) == "ok" &&
    temp.query("PRAGMA foreign_key_check", []).is_empty() &&
    temp.query("SELECT duties,revision FROM management WHERE host='local'", [])
    is [row] &&
    row.text(0) == snapshot.duties &&
    row.int64(1) == snapshot.revision else {
    fail("invalid staged store")
  }
}

///|
fn missing_key() -> @core.Answer {
  @core.Answer::refuse(
    BadCredential,
    "Backup key unavailable.",
    "Check optokens and set DOCKHAND_BACKUP_KEY in the dockhand profile to a Fernet key.",
  )
}

///|
fn invalid_archive() -> @core.Answer {
  @core.Answer::refuse(
    BadInput,
    "Cannot authenticate or validate the backup.",
    "Use an intact backup and the original DOCKHAND_BACKUP_KEY in dockhand optokens.",
  )
}

///|
/// Authenticated plaintext is still untrusted. Expose neither parser nor
/// provider diagnostics, including on a failure before staging.
async fn checked_archive(
  archive : String,
) -> Result[(@core.Snapshot, Key), @core.Answer] {
  try {
    let token = match
      @core.sealed_token(@json.parse(archive, reject_duplicate_keys=true)) {
      Err(answer) => return Err(answer)
      Ok(token) => token
    }
    guard backup_key() is Some(key) else { return Err(missing_key()) }
    let data = @json.parse(
      @utf8.decode(key.unseal(token)),
      reject_duplicate_keys=true,
    )
    match @core.snapshot_of(data) {
      Err(answer) => Err(answer)
      Ok(snapshot) => {
        stage(snapshot)
        Ok((snapshot, key))
      }
    }
  } catch {
    _ => Err(invalid_archive())
  }
}

///|
/// A retained enrollment can be backed up offline. Never choose between
/// multiple active duty sets by name or observation order.
async fn backup(
  store : @db.Store,
  host : String?,
  rollback : String?,
) -> @core.Answer {
  if rollback is Some(id) {
    let rows = store.read(tx => {
      tx.query("SELECT archive FROM rollbacks WHERE plan=?", [Text(id)])
    })
    guard rows is [row] else {
      return @core.Answer::usage(
        "Use the rollback ID of a completed restore on this store.",
      )
    }
    let archive = row.text(0)
    return match checked_archive(archive) {
      Ok(_) => Report(report=archive)
      Err(answer) => answer
    }
  }
  guard backup_key() is Some(key) else { return missing_key() }
  store.read(tx => {
    let saved = intents(tx)
    let state = match host {
      Some(id) => {
        guard saved.get(id) is Some(value) else {
          return @core.Answer::usage(
            "No enrollment for --host. Check dockhand ls.",
          )
        }
        value
      }
      None if saved.length() == 1 => saved.values().next().unwrap()
      None =>
        match saved.values().filter(v => v.duties != "").collect() {
          [] => Intent::{ duties: "", revision: 0L, }
          [one] => one
          _ =>
            return @core.Answer::usage(
              "Back up each enrollment with --host from dockhand ls.",
            )
        }
    }
    @core.Answer::Report(report=key.archive(tx, state))
  })
}

///|
/// Verification leaves the destination unopened. A restore uses the same
/// identity, plan and revision checks as an enrollment change.
fn verification(snapshot : @core.Snapshot) -> @core.Answer {
  let fields : Json = {
    "verified": true,
    "schema": ToJson::to_json(snapshot.schema),
    "duties": Json::string(snapshot.duties),
    "revision": ToJson::to_json(snapshot.revision),
    "cursor": ToJson::to_json(snapshot.cursor),
  }
  Report(report=fields.stringify())
}
