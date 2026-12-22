// tide-cli skeleton 42, 86d81f563c598d49: tide-cli upgrade rewrites this file while the hash matches the rest of it; delete this line to keep your edits.

///|
/// Why an operator's credential, or an irreversible command's confirmation,
/// was refused: each is a refusal of the tool's, its code named beside it.
#derive(Eq, Debug)
pub(all) suberror OperatorError {
  /// `bad_credential`: a credential revoked, never issued, or not one;
  /// says which.
  Bad(String)
  /// `no_plan`: no plan has the id, or it was planned by another operator
  /// or for another request; says which.
  NoPlan(String)
  /// `plan_used`: the plan was confirmed before.
  PlanUsed
  /// `plan_expired`: the plan is past its time.
  PlanExpired
  /// `plan_changed`: what the command would do now is not what its plan
  /// said: the plan it would answer now.
  PlanChanged(String)
}

///|
/// How long a plan may be confirmed for, in milliseconds: 10 minutes.
pub const PLAN_MS : Int64 = 600000L

///|
/// What starts every credential: a bearer token that is one is told from
/// any other the tool takes.
pub let prefix : String = "op_"

///|
/// The tables of operators, kept beside the store's own; `@db.open` makes
/// them, given as its `tables`. A credential is kept as its token's
/// SHA-256, never the token. The audit refuses every update and delete,
/// in the store itself: a row once appended stays as it is.
pub let tables : String =
  #|CREATE TABLE IF NOT EXISTS operator_credentials (
  #|  id TEXT PRIMARY KEY,
  #|  operator TEXT NOT NULL,
  #|  role TEXT NOT NULL,
  #|  contact TEXT NOT NULL,
  #|  hash TEXT NOT NULL UNIQUE,
  #|  issued INTEGER NOT NULL,
  #|  revoked INTEGER
  #|);
  #|CREATE INDEX IF NOT EXISTS operator_credentials_operator
  #|  ON operator_credentials (operator, revoked);
  #|CREATE TABLE IF NOT EXISTS audit (
  #|  id INTEGER PRIMARY KEY AUTOINCREMENT,
  #|  at INTEGER NOT NULL,
  #|  who TEXT NOT NULL,
  #|  request TEXT NOT NULL,
  #|  outcome TEXT NOT NULL
  #|);
  #|CREATE TRIGGER IF NOT EXISTS audit_no_update BEFORE UPDATE ON audit
  #|BEGIN SELECT RAISE(ABORT, 'the audit is only ever appended to'); END;
  #|CREATE TRIGGER IF NOT EXISTS audit_no_delete BEFORE DELETE ON audit
  #|BEGIN SELECT RAISE(ABORT, 'the audit is only ever appended to'); END;
  #|CREATE TABLE IF NOT EXISTS plans (
  #|  id TEXT PRIMARY KEY,
  #|  who TEXT NOT NULL,
  #|  request TEXT NOT NULL,
  #|  plan TEXT NOT NULL,
  #|  expires INTEGER NOT NULL,
  #|  used INTEGER
  #|);

///|
/// Now, in milliseconds since the epoch.
pub fn now() -> Int64 {
  @env.now().reinterpret_as_int64()
}

///|
/// `n` random bytes from the OS, in hexadecimal: a token, an id.
fn random(n : Int32) -> String raise {
  guard @env.rand(n) is Some(bytes) else { fail("the OS gave no random bytes") }
  @crypto.bytes_to_hex_string(bytes)
}

///|
/// The hash the store keeps of `token`: its SHA-256, in hexadecimal.
fn hashed(token : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(token)))
}

///|
/// A live credential, as the store holds it: never its token.
#derive(Eq, Debug)
pub(all) struct Credential {
  id : String
  operator : String
  role : String
  /// Personal: the tool masks it unless revealed.
  contact : String
  issued : Int64
}

///|
/// A credential as its changes show it: no token, no hash, and nothing
/// personal, since every reader of the changes reads it.
fn state(
  operator : String,
  role : String,
  issued : Int64,
  revoked : Int64?,
) -> Json {
  {
    "operator": Json::string(operator),
    "role": Json::string(role),
    "issued": Json::number(issued.to_double()),
    "revoked": match revoked {
      Some(at) => Json::number(at.to_double())
      None => Json::null()
    },
  }
}

///|
/// Issues `operator` a credential of `role`, in the write `tx`: the
/// credential and its token, which is shown once and kept only as its hash.
/// Its issue is a change of the store.
pub fn issue(
  tx : @db.Tx,
  operator~ : String,
  role~ : String,
  contact~ : String,
  now~ : Int64 = now(),
) -> (Credential, String) raise {
  let id = random(8)
  let token = prefix + random(32)
  tx.execute(
    "INSERT INTO operator_credentials VALUES (?, ?, ?, ?, ?, ?, NULL)",
    [
      Text(id),
      Text(operator),
      Text(role),
      Text(contact),
      Text(hashed(token)),
      Int64(now),
    ],
  )
  tx.change(
    kind="credential",
    id~,
    from=None,
    to=Some(state(operator, role, now, None)),
  )
  ({ id, operator, role, contact, issued: now, }, token)
}

///|
/// Every live credential, of `operator` alone when given, oldest first.
pub fn live(tx : @db.Tx, operator? : String) -> Array[Credential] raise {
  let operator : @moondb.Value = match operator {
    Some(operator) => Text(operator)
    None => Null
  }
  tx
  .query(
    "SELECT \{columns} FROM operator_credentials WHERE (?1 IS NULL OR operator = ?1) AND revoked IS NULL ORDER BY issued, id",
    [operator],
  )
  .map(credential)
}

///|
/// The columns `credential` decodes, in its order.
let columns = "id, operator, role, contact, issued"

///|
fn credential(row : @moondb.Row) -> Credential raise {
  {
    id: row.text(0),
    operator: row.text(1),
    role: row.text(2),
    contact: row.text(3),
    issued: row.int64(4),
  }
}

///|
/// Ends each of `credentials` as of `now`, recording the changes.
pub fn revoke(
  tx : @db.Tx,
  credentials : Array[Credential],
  now~ : Int64 = now(),
) -> Unit raise {
  for credential in credentials {
    tx.execute(
      "UPDATE operator_credentials SET revoked = ? WHERE id = ? AND revoked IS NULL",
      [Int64(now), Text(credential.id)],
    )
    tx.change(
      kind="credential",
      id=credential.id,
      from=Some(
        state(credential.operator, credential.role, credential.issued, None),
      ),
      to=Some(
        state(
          credential.operator,
          credential.role,
          credential.issued,
          Some(now),
        ),
      ),
    )
  }
}

///|
/// The live credential whose token is `token`, found by its hash, so no
/// token is compared; read from the store, so a revoke on one server is
/// refused on every server sharing it. A token revoked or never issued is
/// `Bad`.
pub fn verify(store : @db.Store, token : String) -> Credential raise {
  guard token.has_prefix(prefix) else {
    raise Bad("it is no operator's credential")
  }
  let rows = store.read(tx => {
    tx.query(
      "SELECT \{columns}, revoked IS NOT NULL FROM operator_credentials WHERE hash = ?",
      [Text(hashed(token))],
    )
  })
  guard rows is [row] else { raise Bad("no operator was issued it") }
  if row.int(5) != 0 {
    raise Bad("it was revoked")
  }
  credential(row)
}

///|
/// Who sent a bearer token: an operator, by the credential it is, or
/// another the tool takes, a user, as that verifier answered.
#derive(Eq, Debug)
pub(all) enum Bearer[U] {
  Operator(Credential)
  User(U)
}

///|
/// Who sent `token`, told by its prefix: an operator's credential is
/// verified as `verify` does, any other token by `user`, the verifier of
/// the tool's other credential. Either refusal is its verifier's.
pub fn[U] bearer(
  store : @db.Store,
  token : String,
  user~ : (String) -> U raise,
) -> Bearer[U] raise {
  if token.has_prefix(prefix) {
    Operator(verify(store, token))
  } else {
    User(user(token))
  }
}

///|
/// Appends one row to the audit, in a write of its own, so it is kept
/// whether the call it records was answered or refused: `who` called,
/// `request` whole, and its `outcome`, `answered` or the refusal's code.
pub fn audit(
  store : @db.Store,
  who~ : String,
  request~ : Json,
  outcome~ : String,
  now~ : Int64 = now(),
) -> Unit raise {
  store.write(dry_run=false, tx => {
    tx.execute(
      "INSERT INTO audit (at, who, request, outcome) VALUES (?, ?, ?, ?)",
      [Int64(now), Text(who), Text(request.stringify()), Text(outcome)],
    )
  })
  |> ignore
}

///|
/// One row of the audit.
#derive(Eq, Debug)
pub(all) struct Audited {
  at : Int64
  who : String
  request : String
  outcome : String
}

///|
/// Every row of the audit, oldest first.
pub fn audited(store : @db.Store) -> Array[Audited] raise {
  store
  .read(tx => {
    tx.query("SELECT at, who, request, outcome FROM audit ORDER BY id", [])
  })
  .map(row => {
    at: row.int64(0),
    who: row.text(1),
    request: row.text(2),
    outcome: row.text(3),
  })
}

///|
/// A plan, recorded: its id, which `--confirm` names, until when it may be
/// confirmed, and what the command would do.
#derive(Eq, Debug)
pub(all) struct Plan {
  id : String
  expires : Int64
  plan : String
}

///|
/// What an irreversible command answers: its plan, asked without a confirm
/// id, which changed nothing, or what its run answered, confirmed.
#derive(Eq, Debug)
pub(all) enum Confirmed[T] {
  Planned(Plan)
  Ran(T)
}

///|
/// Runs the irreversible `request` of `who` by its plan, the whole protocol
/// of `--confirm`. Without `confirm` it records and answers the plan, what
/// `decide` says it would do, good for `PLAN_MS`, and nothing else is
/// written. With `confirm`, the plan's id, it runs `run` in one write, the
/// plan marked used in the same write, once the same `who` planned it for
/// the same `request`, it was never used, it is within its time, and what
/// `decide` says it would do now is still what it said; else refused
/// `NoPlan`, `PlanUsed`, `PlanExpired` or `PlanChanged`, and nothing is
/// written. `request` is the request as sent: its field `confirm`, the
/// plan's id or none, is no part of what it asks, so one planned and its
/// confirmation are the same request.
pub fn[T] irreversible(
  store : @db.Store,
  who~ : String,
  request~ : Json,
  confirm~ : String?,
  decide : (@db.Tx) -> String raise,
  run : (@db.Tx) -> T raise,
  now~ : Int64 = now(),
) -> Confirmed[T] raise {
  let request = asked(request)
  match confirm {
    None => Planned(plan(store, who~, request~, decide, now~))
    Some(id) => Ran(confirmed(store, id~, who~, request~, decide, run, now~))
  }
}

///|
/// What `request` asks: it without its field `confirm`.
fn asked(request : Json) -> Json {
  guard request is Object(fields) else { return request }
  let fields = fields.copy()
  fields.remove("confirm")
  Json::object(fields)
}

///|
/// Records the plan of the irreversible `request` of `who`, what `decide`
/// says it would do read in the same write, and answers it, good for
/// `PLAN_MS`. Nothing else is written: the plan is no change of the store.
fn plan(
  store : @db.Store,
  who~ : String,
  request~ : Json,
  decide : (@db.Tx) -> String raise,
  now~ : Int64,
) -> Plan raise {
  store.write(dry_run=false, tx => {
    let plan = decide(tx)
    let id = random(8)
    let expires = now + PLAN_MS
    tx.execute("INSERT INTO plans VALUES (?, ?, ?, ?, ?, NULL)", [
      Text(id),
      Text(who),
      Text(request.stringify()),
      Text(plan),
      Int64(expires),
    ])
    { id, expires, plan, }
  }).0
}

///|
/// Runs the irreversible `request` of `who`, `run`, in one write, once its
/// plan `id` is confirmed and marked used in the same write: the same `who`
/// planned it for the same `request`, it was never used, it is within its
/// time, and what `decide` says it would do now is still what it said.
/// Else refused `NoPlan`, `PlanUsed`, `PlanExpired` or `PlanChanged`, and
/// nothing is written.
fn[T] confirmed(
  store : @db.Store,
  id~ : String,
  who~ : String,
  request~ : Json,
  decide : (@db.Tx) -> String raise,
  run : (@db.Tx) -> T raise,
  now~ : Int64,
) -> T raise {
  // A refusal is answered out of the write, so nothing it read is written.
  let (ran, _) = store.write(dry_run=false, tx => {
    let rows = tx.query(
      "SELECT who, request, plan, expires, used IS NOT NULL FROM plans WHERE id = ?",
      [Text(id)],
    )
    guard rows is [row] else {
      return Err(NoPlan("no plan has the id `\{id}`"))
    }
    if row.text(0) != who || row.text(1) != request.stringify() {
      return Err(
        NoPlan(
          "the plan `\{id}` was planned by another operator, or for another request",
        ),
      )
    }
    if row.int(4) != 0 {
      return Err(PlanUsed)
    }
    if row.int64(3) <= now {
      return Err(PlanExpired)
    }
    let plan = decide(tx)
    if row.text(2) != plan {
      return Err(PlanChanged(plan))
    }
    tx.execute("UPDATE plans SET used = ? WHERE id = ?", [Int64(now), Text(id)])
    Ok(run(tx))
  })
  match ran {
    Ok(answer) => answer
    Err(error) => raise error
  }
}
