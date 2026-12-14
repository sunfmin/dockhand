///|
/// The binary's name, as its messages write it.
pub let binary : String = "dockhand"

///|
/// A command, as data: what the binary parsed.
#derive(Eq, Debug)
pub(all) enum Request {
  /// `dockhand doctor`.
  Doctor
  Legacy
  Report
  Inventory(host~ : String?)
  Environment(user~ : String)
  Account(AccountCommand)
  Migrate(Migration)
  Dev(DevCommand)
  Manage(Change)
  Incidents(id~ : String?)
  RelayHost(HostOp)
  Relay(verb~ : String, route~ : Route, confirm~ : String?, dry_run~ : Bool)
  Mac(verb~ : String, name~ : String?, confirm~ : String?, dry_run~ : Bool)
  Mapping(
    verb~ : String,
    node~ : String,
    port~ : String?,
    psid~ : String?,
    confirm~ : String?,
    dry_run~ : Bool,
  )
  Rex(verb~ : String, force~ : Bool, confirm~ : String?, dry_run~ : Bool)
  Service(verb~ : String, id~ : String?, confirm~ : String?, dry_run~ : Bool)
  History(History)
  Throughput(node~ : String, key~ : String, confirm~ : String?, dry_run~ : Bool)
  Diagnose(peer~ : String, side~ : String, relay_port~ : Int32?)
  Replay(observations~ : String)
  Plan(paths~ : String)
  /// `dockhand changes [--since <cursor>] [--follow]`: a stream, whose
  /// events `--follow` emits.
  Changes(
    since~ : String?,
    follow~ : Bool,
    change_kind~ : String?,
    limit~ : Int32,
  )
  /// `dockhand db <verb>`.
  Db(DbVerb)
  Backup(host~ : String?, rollback~ : String?)
  Verify(archive~ : String)
  Restore(
    archive~ : String,
    host~ : String,
    confirm~ : String?,
    dry_run~ : Bool,
  )
  /// Run dependency checks once for this local request key.
  Preflight(key~ : String, confirm~ : String?, dry_run~ : Bool)
  /// `dockhand job <verb> [<id>]`: the jobs, each by its id.
  Job(JobVerb)
  /// `dockhand operator <verb>`: the operators' credentials.
  Operator(OperatorVerb)
}

///|
/// The verbs of `dockhand job`, but `run`, the binary's own, never a
/// request.
#derive(Eq, Debug)
pub(all) enum JobVerb {
  /// `job list`: every job.
  List
  /// `job show <id>`: the job's state.
  Show(id~ : String)
  /// `job wait <id> [--timeout <seconds>]`: its answer, once it has one.
  Wait(id~ : String, timeout~ : Int32?)
  /// `job follow <id>`: a stream, its events then its answer.
  Follow(id~ : String)
  /// `job cancel <id>`.
  Cancel(id~ : String, confirm~ : String?, dry_run~ : Bool)
  /// `job resume <id>`: a lost job queued again.
  Resume(id~ : String, confirm~ : String?, dry_run~ : Bool)
}

///|
/// Whether `request` names work a stored job can run: a dependency preflight,
/// or a scheduled service check with its object. Declared here, once.
pub fn Request::job(self : Request) -> Bool {
  self.contract().job
}

///|
/// The verbs of `dockhand operator`.
#derive(Eq, Debug)
pub(all) enum OperatorVerb {
  /// `operator issue --operator <name> --role <role> [--contact <text>]
  /// [--dry-run]`: a credential issued to one person, shown once.
  Issue(
    operator~ : String,
    role~ : Role,
    contact~ : String,
    grant~ : Grant,
    dry_run~ : Bool,
  )
  /// `operator revoke --operator <name> [--credential <id>] [--confirm
  /// <plan-id>]`: every credential of the person ended, or the one named.
  /// Irreversible: without `--confirm` it answers its plan.
  Revoke(
    operator~ : String,
    credential~ : String?,
    confirm~ : String?,
    dry_run~ : Bool,
  )
  /// `operator list [--reveal]`: every live credential, never a token.
  List(reveal~ : Bool)
}

///|
/// A scoped role is independent of the diagnostic roles.
#derive(Eq, Debug)
pub(all) enum Role {
  Viewer
  Editor
  User
  Admin
  Owner
}

///|
/// What a request needs from the machine that answers it: its least role and
/// whether its call is audited, whether it previews, and whether a stored job
/// can run it. One total `match`, so a command added to `Request` without
/// these does not compile.
#derive(Eq, Debug)
pub(all) struct Contract {
  role : Role
  audited : Bool
  preview : Bool
  job : Bool
}

///|
pub fn Role::all() -> Array[Role] {
  [Viewer, Editor, User, Admin, Owner]
}

///|
/// A delegated role cannot inherit global diagnostic or owner privileges.
pub fn Role::admits(
  self : Role,
  required : Role,
) -> Bool where {
  proof_ensure: result => {
    match required {
      Owner =>
        match self {
          Owner => result
          _ => !result
        }
      _ => true
    }
  },
} {
  match (self, required) {
    (Owner, _)
    | (Admin, Admin)
    | (User, User)
    | (Editor, Editor)
    | (Editor, Viewer)
    | (Viewer, Viewer) => true
    _ => false
  }
}

///|
pub impl @help.Table for Role with fn code(self) {
  match self {
    Viewer => "viewer"
    Editor => "editor"
    User => "user"
    Admin => "admin"
    Owner => "owner"
  }
}

///|
pub impl @help.Table for Role with fn help(self) {
  match self {
    Viewer => "Read discovery, diagnostics, changes and masked operator names."
    Editor => "Viewer plus diagnostic jobs."
    User => "Read your own environment and Rex access on the granted host."
    Admin => "Inspect the granted host and manage its delegated duties."
    Owner =>
      "Full authority on this store, including credential and export access."
  }
}

///|
/// The role whose code is `code`, if one is.
pub fn Role::parse(code : String) -> Role? {
  Role::all().iter().find_first(role => @help.Table::code(role) == code)
}

///|
/// A contract with the given fields; the defaults describe a read by a
/// viewer that previews nothing and runs no job.
fn contract_of(
  role~ : Role = Viewer,
  audited~ : Bool = false,
  preview~ : Bool = false,
  job~ : Bool = false,
) -> Contract {
  Contract::{ role, audited, preview, job, }
}

///|
/// The total contract of `request`: who may run it, what it audits, whether
/// it previews, and whether a stored job runs it.
pub fn Request::contract(self : Request) -> Contract {
  match self {
    Doctor | Diagnose(..) | Replay(..) | Plan(..) => contract_of()
    Report => contract_of()
    Legacy => contract_of(role=Owner)
    Inventory(..) | Changes(..) | Incidents(..) | History(_) => contract_of()
    Environment(..) => contract_of(role=User)
    Account(c) =>
      contract_of(role=Owner, audited=c.verb != "inspect", preview=c.dry_run)
    Migrate(c) =>
      contract_of(
        role=Owner,
        audited=!(c.verb is ("handoff" | "compare" | "verify")),
        preview=c.dry_run,
      )
    Dev(c) =>
      contract_of(
        role=Owner,
        audited=!(c.verb is ("catalog" | "inspect")),
        preview=c.dry_run,
      )
    Manage(change) =>
      contract_of(role=Admin, audited=true, preview=change.dry_run)
    RelayHost({ verb: "init" | "retire" | "firewall", dry_run, .. }) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    RelayHost({ dry_run, .. }) => contract_of(role=Owner, preview=dry_run)
    Relay(verb="report", dry_run~, ..) =>
      contract_of(audited=true, preview=dry_run)
    Relay(verb="ls" | "inspect", dry_run~, ..) =>
      contract_of(role=Owner, preview=dry_run)
    Relay(dry_run~, ..) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Mac(verb="apply", dry_run~, ..) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Mac(verb="bootstrap" | "profile" | "check", dry_run~, ..) =>
      contract_of(role=Owner, preview=dry_run)
    Mac(dry_run~, ..) => contract_of(role=Owner, preview=dry_run)
    Mapping(verb="inspect", dry_run~, ..) =>
      contract_of(role=Owner, preview=dry_run)
    Mapping(verb="import", dry_run=true, ..) =>
      contract_of(role=Owner, audited=true, preview=true)
    Mapping(dry_run~, ..) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Rex(verb="inspect" | "ls", dry_run~, ..) =>
      contract_of(role=Owner, preview=dry_run)
    Rex(dry_run~, ..) => contract_of(role=Owner, audited=true, preview=dry_run)
    Service(verb="check", id=Some(_), dry_run~, ..) =>
      contract_of(preview=dry_run, job=true)
    Service(verb="status" | "check", dry_run~, ..) =>
      contract_of(preview=dry_run)
    Service(dry_run~, ..) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Throughput(dry_run~, ..) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Db(_) | Backup(..) | Verify(..) => contract_of(role=Owner)
    Restore(dry_run~, ..) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Preflight(dry_run~, ..) =>
      contract_of(role=Editor, audited=true, preview=dry_run, job=true)
    Job(Cancel(dry_run~, ..) | Resume(dry_run~, ..)) =>
      contract_of(role=Editor, audited=true, preview=dry_run)
    Job(_) => contract_of()
    Operator(Issue(dry_run~, ..) | Revoke(dry_run~, ..)) =>
      contract_of(role=Owner, audited=true, preview=dry_run)
    Operator(List(reveal=false)) => contract_of()
    Operator(List(reveal=true)) => contract_of(role=Owner, audited=true)
  }
}

///|
/// The least role that may run `self`, and whether its call is a row of the
/// audit, answered or refused: a write, or a read that reveals personal
/// fields. Revealing personal fields takes `Owner`.
pub fn Request::rule(self : Request) -> (Role, Bool) {
  let contract = self.contract()
  (contract.role, contract.audited)
}

///|
/// A field of an answer that holds personal information: its type marks it
/// in the code, and it is written masked unless revealed.
#derive(Eq, Debug)
pub(all) struct Personal {
  text : String
  revealed : Bool
}

///|
/// `text`, personal: masked until revealed.
pub fn Personal::new(text : String) -> Personal {
  { text, revealed: false, }
}

///|
/// `self`, revealed when `reveal` is.
pub fn Personal::reveal(self : Personal, reveal : Bool) -> Personal {
  { text: self.text, revealed: self.revealed || reveal, }
}

///|
/// A live credential, as `operator list` answers it: never its token.
#derive(Eq, Debug)
pub(all) struct Listed {
  credential : String
  operator : String
  role : Role
  grant : Grant
  contact : Personal
  issued : Int64
}

///|
/// Who asks for a command, which `handle` decides from, never from the path
/// it was sent to: the `Operator` whose credential the authenticator
/// verified, by name and role; `local` on a local run, which holds the
/// store itself; `Anyone` when no credential was sent.
#derive(Eq, Debug)
pub(all) enum Caller {
  Anyone
  Operator(name~ : String, role~ : Role, credential~ : String, grant~ : Grant)
}

///|
/// The caller of a local run: the operator who holds the store, every role
/// theirs. `operator issue` refuses the name.
pub let here : Caller = Operator(
  name="local",
  role=Owner,
  credential="",
  grant=unscoped,
)

///|
/// Who `self` is, as the audit and a plan record it.
pub fn Caller::who(self : Caller) -> String {
  match self {
    Anyone => "anyone"
    Operator(name~, ..) => name
  }
}

///|
/// Why `self` may not run `request`, or `None` when it may: an operator
/// whose role admits the request's, as `Request::rule` declares it.
pub fn Caller::refusal(self : Caller, request : Request) -> Refusal? {
  guard self is Operator(name~, role~, grant~, ..) else {
    return Some(NoCredential)
  }
  let allowed = match (role, request) {
    (Admin, Inventory(host=Some(host)) | Manage({ host, .. })) =>
      grant.host == host
    (User, Environment(user~)) => name == user
    _ => role.admits(request.rule().0)
  }
  if allowed {
    None
  } else {
    Some(RoleNeeded)
  }
}

///|
pub const PAGE_SIZE : Int32 = 100

///|
/// The largest file a command takes, in bytes: one larger is refused
/// `too_large`, before it is read locally, and once the server has read
/// past it when served.
pub const MAX_FILE : Int64 = 65536L

///|
/// The verbs of `dockhand db`.
#derive(Eq, Debug)
pub(all) enum DbVerb {
  /// `dockhand db export`: the whole store, as JSON.
  Export
}

///|
/// What `doctor` found, and the line that fixes it.
#derive(Eq, Debug)
pub(all) struct Finding {
  finding : String
  fix : String
}

///|
/// Why `dockhand` refused a command.
#derive(Eq, Debug)
pub(all) enum Refusal {
  /// The arguments do not parse.
  Usage
  /// The store cannot be opened, read or written.
  BadStore
  /// The store is at a version newer than this binary knows.
  StoreNewer
  /// `changes --since` names a cursor older than the changes kept.
  CursorExpired
  /// A method and path `serve` does not answer.
  UnknownPath
  /// A body sent to `serve` that is not a request.
  BadRequest
  /// `serve` given an address other than loopback.
  NotLoopback
  /// `serve` cannot listen on the address.
  ListenFailed
  /// `--server` cannot be reached.
  NoServer
  /// `/readyz` while `serve` drains.
  NotReady
  /// A file larger than `MAX_FILE`.
  TooLarge
  /// A stream's reader closed it before its answer.
  Closed
  BadInput
  UnknownKind
  UnknownVersion
  UnknownField
  CredentialExists
  /// No job has the id.
  NoJob
  /// `job resume` names a job that is not lost.
  NotLost
  /// The job was canceled.
  Canceled
  /// The job failed.
  JobFailed
  /// No credential where one is needed.
  NoCredential
  /// A credential forged, ended, revoked, or never issued.
  BadCredential
  /// A caller whose role does not admit the command.
  RoleNeeded
  /// `--confirm` names no plan of the caller's for the request.
  NoPlan
  /// `--confirm` names a plan confirmed before.
  PlanUsed
  /// `--confirm` names a plan past its time.
  PlanExpired
  /// What the command would do is no longer what its plan said.
  PlanChanged
}

///|
/// Every refusal, in the order the manual lists them.
pub fn Refusal::all() -> Array[Refusal] {
  [
    Usage,
    BadStore,
    StoreNewer,
    CursorExpired,
    UnknownPath,
    BadRequest,
    NotLoopback,
    ListenFailed,
    NoServer,
    NotReady,
    TooLarge,
    Closed,
    BadInput,
    UnknownKind,
    UnknownVersion,
    UnknownField,
    CredentialExists,
    NoJob,
    NotLost,
    Canceled,
    JobFailed,
    NoCredential,
    BadCredential,
    RoleNeeded,
    NoPlan,
    PlanUsed,
    PlanExpired,
    PlanChanged,
  ]
}

///|
pub impl @help.Table for Refusal with fn code(self) {
  match self {
    Usage => "usage"
    BadStore => "bad_store"
    StoreNewer => "store_newer"
    CursorExpired => "cursor_expired"
    UnknownPath => "unknown_path"
    BadRequest => "bad_request"
    NotLoopback => "not_loopback"
    ListenFailed => "listen_failed"
    NoServer => "no_server"
    NotReady => "not_ready"
    TooLarge => "too_large"
    Closed => "closed"
    BadInput => "bad_input"
    UnknownKind => "unknown_kind"
    UnknownVersion => "unknown_version"
    UnknownField => "unknown_field"
    CredentialExists => "credential_exists"
    NoJob => "no_job"
    NotLost => "not_lost"
    Canceled => "canceled"
    JobFailed => "job_failed"
    NoCredential => "no_credential"
    BadCredential => "bad_credential"
    RoleNeeded => "role_needed"
    NoPlan => "no_plan"
    PlanUsed => "plan_used"
    PlanExpired => "plan_expired"
    PlanChanged => "plan_changed"
  }
}

///|
pub impl @help.Table for Refusal with fn help(self) {
  match self {
    Usage =>
      "The arguments do not parse: the message names what is wrong, and the command's `--help` says what it takes."
    BadStore =>
      "The store (`--db`, `DOCKHAND_DB`) cannot be opened, read or written: the message names the file and SQLite's reason."
    StoreNewer =>
      "The store is at a version newer than this binary knows: upgrade `dockhand`; an older binary never writes it."
    CursorExpired =>
      "`changes --since` names a cursor older than the changes the store keeps: read the store whole again, then follow on from the cursor it answers."
    UnknownPath =>
      "A method and path `serve` does not answer (404): `dockhand help api` lists those it does."
    BadRequest =>
      "The body sent to `serve` is not a request (400): send the whole request as JSON, as `dockhand --server` does."
    NotLoopback =>
      "`serve` was given an address other than loopback: use numeric loopback or a verified Tailscale endpoint from dockhand serve --help."
    ListenFailed =>
      "`serve` cannot listen on the address, such as a port in use: the message says why."
    NoServer =>
      "`--server` (`DOCKHAND_SERVER`) cannot be reached, or answered what is not an answer (502): check `dockhand serve` runs there."
    NotReady =>
      "`serve` is draining, sent SIGTERM (503): it answers what it is answering, then ends."
    TooLarge =>
      "A file larger than `dockhand` takes (413), {const:MAX_FILE} bytes: refused before it is read, or once the server has read past it."
    Closed =>
      "The reader of a stream's output closed it before its answer, such as `| head -1`: the command stopped there, and printed nothing more."
    BadInput =>
      "Send one valid JSON request with the fields shown in the API topic."
    UnknownKind => "Use a dockhand.request object."
    UnknownVersion =>
      "Use the request version shown in the API topic or upgrade Dockhand."
    UnknownField => "Remove fields outside the requested command."
    CredentialExists =>
      "Revoke the live credential before changing an operator’s role or contact."
    NoJob => "No job has the id: `dockhand job list` lists them."
    NotLost =>
      "`job resume` names a job that is not lost: only a job whose runner stopped beating its lease is resumed."
    Canceled =>
      "The job was canceled by `job cancel`: it stopped at its next step."
    JobFailed =>
      "The job failed, and the message says why: one lost in a step that cannot be repeated (a payment, a message sent) fails, its fix to run its command again."
    NoCredential =>
      "The command takes an operator's credential and none was sent (401): send the token `operator issue` answered through the dockhand optokens profile."
    BadCredential =>
      "The credential was revoked, or never issued (401): ask an owner for a new one."
    RoleNeeded =>
      "The caller's role does not admit the command (403): the roles are listed above; ask an owner for a credential of the role it needs."
    NoPlan =>
      "`--confirm` names no plan of the caller's for the same command and arguments (404): run it without `--confirm` for its plan."
    PlanUsed =>
      "`--confirm` names a plan confirmed before (409): a plan runs once; run the command without `--confirm` for a new one."
    PlanExpired =>
      "`--confirm` names a plan past its time, 10 minutes (410): run the command without `--confirm` for a new one."
    PlanChanged =>
      "What the command would do is no longer what its plan said (409), and nothing ran: read the plan it would answer now, then confirm a new one."
  }
}

///|
/// One reason a command was refused: its code, what happened, its fix.
#derive(Eq, Debug)
pub(all) struct Fault {
  code : Refusal
  message : String
  fix : String
}

///|
/// What a command answers: the one JSON object it prints. Its lists are
/// `FixedArray`s: `moon prove` 0.1.20261126 cannot read an `Array` in an
/// enum's payload.
#derive(Eq, Debug)
pub(all) enum Answer {
  /// `doctor`'s answer: each finding with its fix.
  Doctor(findings~ : FixedArray[Finding])
  Report(report~ : String)
  Diagnosis(report~ : String)
  /// `serve`'s first line, once it listens: its URL.
  Serving(url~ : String)
  /// `changes`' answer: each change after `--since`, and the store's cursor
  /// to follow on from. Each change is its JSON as text: `moon prove`
  /// cannot read a `Json`.
  Changes(changes~ : FixedArray[String], cursor~ : String)
  /// `db export`'s answer: the whole store, its JSON as text.
  Exported(store~ : String)
  /// Durable association between a caller's key and a preflight job.
  Queued(job~ : String, changed~ : Bool)
  /// A job's state, its JSON as text: `job show`, `cancel` and `resume`.
  JobState(state~ : String)
  /// A `wait` that timed out: the job's state, its JSON as text, with
  /// `"timed_out": true`.
  TimedOut(state~ : String)
  /// `job list`'s answer: every job's state, each its JSON as text.
  Jobs(jobs~ : FixedArray[String])
  /// Existing credential returned on an identical retry, without its token.
  Existing(operator~ : String, role~ : Role, credential~ : String)
  /// `operator issue`'s answer: the credential and its token, shown once,
  /// none for a dry run.
  Issued(
    operator~ : String,
    role~ : Role,
    credential~ : String,
    token~ : String?,
  )
  /// `operator list`'s answer: every live credential.
  Credentials(credentials~ : FixedArray[Listed])
  /// An irreversible command run without `--confirm`: what it would do, and
  /// the plan that confirms it, until `plan_expires`. It changed nothing.
  Planned(
    plan~ : String,
    plan_id~ : String,
    plan_expires~ : Int64,
    confirm~ : String,
  )
  /// `operator revoke`'s answer, confirmed: whether it changed something,
  /// and how many credentials it ended. Irreversible.
  Revoked(changed~ : Bool, credentials~ : Int32)
  /// A refusal, naming every fault at once.
  Refused(error~ : String, faults~ : FixedArray[Fault])
}

///|
/// An exit code: 0 for an answer, 1 to 125 for a refusal, so it never reads
/// as a signal or a shell's own code. Its one constructor checks the bound.
#derive(Eq, Debug)
pub struct ExitCode {
  code : Int32
}

///|
/// The only way to make an exit code: `moon prove` refuses one past 125.
pub fn ExitCode::new(
  code : Int32,
) -> ExitCode where {
  proof_require: 0 <= code && code <= 125,
} {
  { code, }
}

///|
/// The code, for the process to exit with.
pub fn ExitCode::get(self : ExitCode) -> Int32 {
  self.code
}

///|
/// The exit code a command refused for this reason exits with.
pub fn Refusal::exit_code(
  self : Refusal,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Usage => ExitCode::new(2)
    BadStore => ExitCode::new(3)
    StoreNewer => ExitCode::new(4)
    CursorExpired => ExitCode::new(5)
    UnknownPath => ExitCode::new(6)
    BadRequest => ExitCode::new(7)
    NotLoopback => ExitCode::new(8)
    ListenFailed => ExitCode::new(9)
    NoServer => ExitCode::new(10)
    NotReady => ExitCode::new(11)
    TooLarge => ExitCode::new(12)
    Closed => ExitCode::new(13)
    UnknownKind => ExitCode::new(33)
    UnknownVersion => ExitCode::new(34)
    UnknownField => ExitCode::new(35)
    CredentialExists => ExitCode::new(36)
    BadInput => ExitCode::new(14)
    NoJob => ExitCode::new(15)
    NotLost => ExitCode::new(16)
    Canceled => ExitCode::new(17)
    JobFailed => ExitCode::new(18)
    NoCredential => ExitCode::new(21)
    BadCredential => ExitCode::new(23)
    RoleNeeded => ExitCode::new(28)
    NoPlan => ExitCode::new(29)
    PlanUsed => ExitCode::new(30)
    PlanExpired => ExitCode::new(31)
    PlanChanged => ExitCode::new(32)
  }
}

///|
/// The HTTP status a refusal answers with, derived beside its exit code, so
/// a served command and a local one refuse alike.
pub fn Refusal::status(self : Refusal) -> Int32 {
  match self {
    Usage => 400
    BadStore => 500
    StoreNewer => 409
    CursorExpired => 410
    UnknownPath => 404
    BadRequest => 400
    NotLoopback => 400
    ListenFailed => 500
    NoServer => 502
    NotReady => 503
    TooLarge => 413
    // No one reads it: the client that would have closed the request.
    Closed => 499
    BadInput | UnknownKind | UnknownVersion | UnknownField => 400
    CredentialExists => 409
    NoJob => 404
    NotLost => 409
    Canceled => 409
    JobFailed => 500
    NoCredential | BadCredential => 401
    RoleNeeded => 403
    NoPlan => 404
    PlanUsed | PlanChanged => 409
    PlanExpired => 410
  }
}

///|
/// The HTTP status of an answer: 200, or the first fault's.
pub fn Answer::status(self : Answer) -> Int32 {
  match self {
    Refused(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.status()
      } else {
        500
      }
    _ => 200
  }
}

///|
/// The answer when the arguments did not parse: `message` says why.
pub fn Answer::usage(message : String) -> Answer {
  Answer::refuse(
    Usage,
    message,
    "run `\{binary} --help`, then the command with what it takes",
  )
}

///|
/// The answer refusing for `code`: `message` says what happened, `fix` what
/// to do.
pub fn Answer::refuse(code : Refusal, message : String, fix : String) -> Answer {
  Refused(error=message, faults=[{ code, message, fix, }])
}

///|
/// The exit code: derived here, from the first fault's refusal.
pub fn Answer::exit_code(
  self : Answer,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Refused(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.exit_code()
      } else {
        ExitCode::new(1)
      }
    // A wait that timed out: not a refusal, the job's state.
    TimedOut(..) => ExitCode::new(19)
    _ => ExitCode::new(0)
  }
}

///|
/// A preview never appends an audit row or starts a runner.
pub fn Request::preview(self : Request) -> Bool {
  self.contract().preview
}

///|
/// Keep identifiers safe to include in undo and confirmation commands.
fn identifier(text : String) -> Bool {
  text != "" &&
  !text.contains("op_") &&
  text.length() <= 128 &&
  !text.has_prefix("-") &&
  text
  .iter()
  .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.' | '@'))
}

///|
/// The same semantic checks apply to argv, files and served requests.
pub fn validate(request : Request) -> Answer? {
  match request {
    Backup(host=Some(_), rollback=Some(_)) =>
      Some(Answer::usage("Choose either --host or --rollback."))
    Backup(host=Some(host), ..) | Restore(host~, ..) if !valid_host(host) =>
      Some(
        Answer::usage(
          "Use --host with a stable tailnet/node ID from dockhand ls.",
        ),
      )
    Restore(confirm=Some(id), ..) | Backup(rollback=Some(id), ..) if !identifier(
        id,
      ) => Some(Answer::usage("Use the ID from the restore answer."))
    RelayHost(h) if !h.valid() =>
      Some(
        Answer::usage(
          "Check provider, peer, address, listener, source and review flags in dockhand relay-host --help.",
        ),
      )
    Relay(verb~, route~, dry_run~, confirm~) if !route.valid(
        verb,
        dry_run || confirm is Some(_),
      ) ||
      (
        confirm is Some(id) &&
        (dry_run || !identifier(id) || verb is ("sync" | "report"))
      ) =>
      Some(
        Answer::usage(
          "Check relay verb, address, port, identity and review flags in dockhand relay --help.",
        ),
      )
    Mac(verb~, name~, confirm~, dry_run~) => {
      let valid = match (verb, name) {
        ("profile", None) => true
        ("bootstrap" | "apply" | "check", Some(label)) =>
          label != "" &&
          label.length() <= 63 &&
          !label.has_prefix("-") &&
          !label.has_suffix("-") &&
          label.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-'))
        _ => false
      }
      if valid &&
        (verb == "apply" || (!dry_run && confirm is None)) &&
        (confirm is None || (!dry_run && identifier(confirm.unwrap()))) {
        None
      } else {
        Some(
          Answer::refuse(
            Usage,
            "Invalid Mac operation, name or review options.",
            "Run dockhand mac --help. Try dockhand mac check desk or dockhand mac profile.",
          ),
        )
      }
    }
    Account(c) => c.invalid()
    Migrate(c) => c.invalid()
    Dev(c) => c.invalid()
    Manage(change) => change.invalid()
    Incidents(id=Some(id)) if !incident_id(id) =>
      Some(Answer::usage("Use an ID from dockhand incidents."))
    Mapping(verb~, node~, port~, psid~, confirm~, dry_run~) if !(node
      is ("tailscale" | "rex")) ||
      !mapping_verbs.iter().any(v => v.0 == verb) ||
      (verb != "handoff" && (port is Some(_) || psid is Some(_))) ||
      (verb == "inspect" && (dry_run || confirm is Some(_))) ||
      (confirm is Some(id) && (dry_run || !identifier(id))) ||
      (try mapping_port(port, psid) < 0 catch {
        _ => true
      }) =>
      Some(
        Answer::usage(
          "Run dockhand mapping --help. Use tailscale or rex and a valid port within the chosen PSID.",
        ),
      )
    Rex(verb~, force~, confirm~, dry_run~) if !rex_verbs
      .iter()
      .any(entry => entry.0 == verb) ||
      (verb is ("ls" | "inspect") && (force || dry_run || confirm is Some(_))) ||
      (confirm is Some(id) && (dry_run || !identifier(id))) =>
      Some(
        Answer::usage(
          "Check the verb and review options in dockhand rex --help.",
        ),
      )
    Service(verb~, id~, confirm~, dry_run~) if (dry_run && confirm is Some(_)) ||
      !valid_service(verb, id, dry_run || confirm is Some(_)) =>
      Some(
        Answer::usage(
          "Check the verb, ID and review options in dockhand service --help.",
        ),
      )
    Operator(Issue(role~, grant~, contact~, ..)) if !grant.valid(role) ||
      (contact != "" && (!identifier(contact) || !contact.contains("@"))) =>
      Some(
        Answer::usage(
          "Check --host, --duties and --peer in dockhand operator --help. Keep secrets out of contact.",
        ),
      )
    Throughput(node~, key~, confirm~, dry_run~) if !valid_host(node) ||
      !identifier(key) ||
      (dry_run && confirm is Some(_)) =>
      Some(
        Answer::usage(
          "Use network throughput tailnet/node --key ID and choose either --dry-run or --confirm.",
        ),
      )
    History(q) if !q.valid() =>
      Some(
        Answer::usage(
          "Use network history with a node or all, a valid path and increasing Unix ms bounds. Align hourly windows to UTC hours.",
        ),
      )
    Diagnose(peer~, side~, relay_port~) if peer.trim().is_empty() ||
      peer.length() > 255 ||
      !(side is ("a" | "b")) ||
      (relay_port is Some(p) && (p <= 0 || p > 65535)) =>
      Some(
        Answer::usage(
          "Supply a peer, --side a or b and an optional UDP --relay-port from 1 to 65535.",
        ),
      )
    Changes(limit~, ..) if limit <= 0 =>
      Some(Answer::usage("Use a positive --limit."))
    Preflight(key~, ..) if !identifier(key) =>
      Some(Answer::usage("Use a short alphanumeric preflight key."))
    Operator(Issue(operator~, ..) | Revoke(operator~, ..)) if !identifier(
        operator,
      ) => Some(Answer::usage("Use a short alphanumeric operator name."))
    Operator(Revoke(credential=Some(id), ..)) if !identifier(id) =>
      Some(Answer::usage("Use the credential ID from operator list."))
    Restore(confirm=Some(_), dry_run=true, ..)
    | Preflight(confirm=Some(_), dry_run=true, ..)
    | Job(
      Cancel(confirm=Some(_), dry_run=true, ..)
      | Resume(confirm=Some(_), dry_run=true, ..),
    )
    | Operator(Revoke(confirm=Some(_), dry_run=true, ..)) =>
      Some(Answer::usage("Remove --confirm for a dry run."))
    Job(Wait(timeout=Some(t), ..)) if t < 0 || t > 2147483 =>
      Some(Answer::usage("Use a nonnegative timeout in seconds up to 2147483."))
    _ => None
  }
}

///|
/// Use authenticated authority, never a request field, for UID visibility.
pub fn Caller::report_details(
  self : Caller,
) -> Bool where {
  proof_ensure: result => {
    match self {
      Operator(role=Owner, ..) => result
      _ => !result
    }
  },
} {
  match self {
    Operator(role=Owner, ..) => true
    _ => false
  }
}
