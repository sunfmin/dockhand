///|
/// `value` written as JSON, then read back.
fn[T : ToJson + @json.FromJson] round_trip(value : T) -> T raise {
  @json.from_json(@json.parse(ToJson::to_json(value).stringify()))
}

///|
fn assert_contract(
  request : @core.Request,
  role : @core.Role,
  audited~ : Bool,
  preview~ : Bool = false,
  job~ : Bool = false,
) -> Unit raise {
  assert_eq(request.contract(), @core.Contract::{ role, audited, preview, job, })
}

///|
test "a request is its command under `command`" {
  let inventory = @core.Request::Legacy
  assert_eq(round_trip(inventory), inventory)
  assert_contract(inventory, Owner, audited=false)
  let doctor = @core.Request::Doctor
  assert_eq(
    ToJson::to_json(doctor).stringify(),
    "{\"command\":\"doctor\",\"kind\":\"dockhand.request\",\"version\":1}",
  )
  assert_eq(round_trip(doctor), doctor)
}

///|
test "legacy proxy handoff starts with holder inspection and keeps rollback available" {
  guard @core.replacements("test") is Array(rows) else { fail("no checklist") }
  let proxy = rows.filter(row => {
    row is { "source": "mac-host/scripts/mihomo.sh", .. }
  })
  guard proxy
    is [
      {
        "command": "proxy legacy",
        "requires": String(review),
        "rollback": String(undo),
        "acceptance": "pending",
        "retire": False,
        ..
      },
    ] else {
    fail("expected one pending proxy handoff")
  }
  assert_true(review.contains("proxy takeover --dry-run"))
  assert_true(undo.contains("proxy rollback"))
  assert_true(undo.contains("proxy recover"))
}

///|
test "an answer is its fields alone, and reads back" {
  let found = @core.Answer::Doctor(findings=[{ finding: "f", fix: "x", }])
  assert_eq(
    ToJson::to_json(found).stringify(),
    "{\"findings\":[{\"finding\":\"f\",\"fix\":\"x\"}]}",
  )
  assert_eq(round_trip(found), found)
  let refused = @core.Answer::usage("no command `x`")
  assert_eq(
    ToJson::to_json(refused).stringify(),
    "{\"error\":\"no command `x`\",\"faults\":[{\"code\":\"usage\",\"message\":\"no command `x`\",\"fix\":\"run `dockhand --help`, then the command with what it takes\"}]}",
  )
  assert_eq(round_trip(refused), refused)
}

///|
test "a refusal exits with its code, an answer 0" {
  assert_eq(@core.Answer::usage("x").exit_code().get(), 2)
  assert_eq(@core.Answer::refuse(NoRunner, "m", "f").exit_code().get(), 37)
  assert_eq(@core.Answer::Doctor(findings=[]).exit_code().get(), 0)
}

///|
test "every refusal maps to its HTTP status and exit code and answers mirror their first fault" {
  let cases : Array[(@core.Refusal, Int32, Int32)] = [
    (Usage, 400, 2),
    (BadStore, 500, 3),
    (StoreNewer, 409, 4),
    (CursorExpired, 410, 5),
    (UnknownPath, 404, 6),
    (BadRequest, 400, 7),
    (NotLoopback, 400, 8),
    (ListenFailed, 500, 9),
    (NoServer, 502, 10),
    (NotReady, 503, 11),
    (TooLarge, 413, 12),
    (Closed, 499, 13),
    (BadInput, 400, 14),
    (UnknownKind, 400, 33),
    (UnknownVersion, 400, 34),
    (UnknownField, 400, 35),
    (CredentialExists, 409, 36),
    (NoJob, 404, 15),
    (NotLost, 409, 16),
    (NoRunner, 500, 37),
    (Canceled, 409, 17),
    (JobFailed, 500, 18),
    (NoCredential, 401, 21),
    (BadCredential, 401, 23),
    (RoleNeeded, 403, 28),
    (NoPlan, 404, 29),
    (PlanUsed, 409, 30),
    (PlanChanged, 409, 32),
    (PlanExpired, 410, 31),
  ]
  for pair in cases {
    let (code, status, exit) = pair
    assert_eq(code.status(), status)
    assert_eq(code.exit_code().get(), exit)
    assert_eq(@core.Answer::refuse(code, "m", "f").status(), status)
  }
  assert_eq(@core.Answer::Doctor(findings=[]).status(), 200)
  assert_eq(@core.Answer::Refused(error="e", faults=[]).status(), 500)
}

///|
/// A variant with an optional field, its JSON written as `Request` and
/// `Answer` write theirs: by `@core.optional_json` and
/// `@core.optional_from`.
#derive(Eq, Debug)
enum Shape {
  Add(text~ : String, id~ : Int32?)
}

///|
impl ToJson for Shape with fn to_json(self) {
  match self {
    Add(text~, id~) =>
      { "text": ToJson::to_json(text), "id": @core.optional_json(id) }
  }
}

///|
impl @json.FromJson for Shape with fn from_json(json, path) {
  guard json is Object(object) && object.get("text") is Some(String(text)) else {
    raise path.error("an add is `{\"text\", \"id\"}`")
  }
  Add(text~, id=@core.optional_from(object.get("id"), path~))
}

///|
test "an optional field is its value or null, never MoonBit's array" {
  let set = Shape::Add(text="t", id=Some(4))
  assert_eq(ToJson::to_json(set).stringify(), "{\"text\":\"t\",\"id\":4}")
  assert_eq(round_trip(set), set)
  let unset = Shape::Add(text="t", id=None)
  assert_eq(ToJson::to_json(unset).stringify(), "{\"text\":\"t\",\"id\":null}")
  assert_eq(round_trip(unset), unset)
}

///|
test "the store's requests and answers read back" {
  for
    request in [
      @core.Request::Changes(
        since=Some("3"),
        follow=true,
        change_kind=Some("credential"),
        limit=10,
      ),
      Changes(since=None, follow=false, change_kind=None, limit=100),
      Db(Export),
      Backup(host=None, rollback=None),
      Backup(host=Some("net-a/self"), rollback=None),
      Backup(host=None, rollback=Some("123")),
      Verify(archive="{}"),
      Restore(
        archive="{}",
        host="net-a/self",
        confirm=Some("abc"),
        dry_run=false,
      ),
    ] {
    assert_eq(round_trip(request), request)
  }
  assert_eq(
    ToJson::to_json(@core.Request::Db(Export)).stringify(),
    "{\"command\":\"db\",\"verb\":\"export\",\"kind\":\"dockhand.request\",\"version\":1}",
  )
  let changes = @core.Answer::Changes(
    changes=["{\"cursor\":\"1\"}"],
    cursor="1",
  )
  assert_eq(
    ToJson::to_json(changes).stringify(),
    "{\"changes\":[{\"cursor\":\"1\"}],\"cursor\":\"1\"}",
  )
  assert_eq(round_trip(changes), changes)
  let exported = @core.Answer::Exported(store="{\"version\":0,\"tables\":{}}")
  assert_eq(round_trip(exported), exported)
  assert_eq(exported.exit_code().get(), 0)
}

///|
test "the jobs' requests and answers read back; a timed-out wait exits 19" {
  let preflight = @core.Request::Preflight(
    key="check",
    confirm=None,
    dry_run=false,
  )
  for
    (request, preview, job) in [
      (preflight, false, true),
      (Job(Cancel(id="1", confirm=None, dry_run=true)), true, false),
      (Job(Resume(id="1", confirm=None, dry_run=false)), false, false),
    ] {
    assert_eq(round_trip(request), request)
    assert_contract(request, Editor, audited=true, preview~, job~)
  }
  for
    request in [
      @core.Request::Job(List),
      Job(Show(id="1")),
      Job(Wait(id="1", timeout=Some(5))),
      Job(Wait(id="1", timeout=None)),
      Job(Follow(id="1")),
    ] {
    assert_eq(round_trip(request), request)
    assert_contract(request, Viewer, audited=false)
  }
  assert_true(preflight.needs_audit())
  let queued = @core.Answer::Queued(job="1", changed=true)
  let state = "{\"job\":\"1\",\"status\":\"running\",\"command\":{}}"
  for
    answer in [
      queued,
      JobState(state~),
      TimedOut(state~),
      Jobs(jobs=[state]),
      Queued(job="1", changed=false),
    ] {
    assert_eq(round_trip(answer), answer)
  }
  assert_eq(@core.Answer::TimedOut(state~).exit_code().get(), 19)
  assert_eq(@core.Answer::JobState(state~).exit_code().get(), 0)
  assert_eq(@core.Refusal::JobFailed.exit_code().get(), 18)
}

///|
test "the operators' requests and answers read back; a role, a contact and a plan are written as the manual says" {
  for
    request in [
      @core.Request::Operator(
        Issue(
          operator="ana",
          role=Editor,
          grant=@core.unscoped,
          contact="a@x",
          dry_run=false,
        ),
      ),
      Operator(
        Revoke(
          operator="ana",
          credential=Some("c1"),
          confirm=None,
          dry_run=true,
        ),
      ),
      Operator(
        Revoke(
          operator="ana",
          credential=None,
          confirm=Some("p1"),
          dry_run=false,
        ),
      ),
      Operator(List(reveal=true)),
    ] {
    assert_eq(round_trip(request), request)
  }
  let list : @core.Request = @json.from_json(
    @json.parse(
      "{\"command\":\"operator\",\"verb\":\"list\",\"kind\":\"dockhand.request\",\"version\":1}",
    ),
  )
  assert_eq(list, Operator(List(reveal=false)))
  let listed : @core.Listed = {
    credential: "c1",
    operator: "ana",
    role: Viewer,
    grant: @core.unscoped,
    contact: @core.Personal::new("ana@example.com"),
    issued: 1L,
  }
  let credentials = @core.Answer::Credentials(credentials=[listed])
  assert_eq(
    ToJson::to_json(credentials).stringify(),
    "{\"credentials\":[{\"credential\":\"c1\",\"operator\":\"ana\",\"role\":\"viewer\",\"contact\":\"a***\",\"issued\":1}]}",
  )
  let revealed = @core.Answer::Credentials(credentials=[
    { ..listed, contact: listed.contact.reveal(true), },
  ])
  assert_true(
    ToJson::to_json(revealed).stringify().contains("\"ana@example.com\""),
  )
  assert_eq(round_trip(revealed), revealed)
  let planned = @core.Answer::Planned(
    plan="ends 1 credential of `ana`: `c1`",
    plan_id="p1",
    plan_expires=2L,
    confirm="\{@core.binary} operator revoke --operator ana --confirm p1",
  )
  assert_true(
    ToJson::to_json(planned).stringify().has_suffix("\"changed\":false}"),
  )
  for
    answer in [
      planned,
      Existing(operator="ana", role=Admin, credential="c1"),
      Revoked(changed=false, credentials=0),
      Revoked(changed=true, credentials=1),
      Issued(operator="ana", role=Admin, credential="c1", token=Some("op_t")),
      Issued(operator="ana", role=Admin, credential="c1", token=None),
    ] {
    assert_eq(round_trip(answer), answer)
  }
  assert_true(
    ToJson::to_json(
      @core.Answer::Issued(
        operator="ana",
        role=Admin,
        credential="c1",
        token=None,
      ),
    )
    .stringify()
    .contains(
      "\"undo\":[\"\{@core.binary} operator revoke --operator ana --credential c1\"]",
    ),
  )
}

///|
test "a caller runs a command its role admits, else role_needed; none sent, no_credential; revealing takes an owner" {
  let caller = (role : @core.Role) => {
    @core.Caller::Operator(
      name="ana",
      role~,
      credential="id",
      grant=@core.unscoped,
    )
  }
  let issue = @core.Request::Operator(
    Issue(
      operator="bo",
      role=Viewer,
      grant=@core.unscoped,
      contact="",
      dry_run=false,
    ),
  )
  assert_eq(caller(Viewer).refusal(Doctor), None)
  assert_eq(caller(Viewer).refusal(issue), Some(RoleNeeded))
  assert_eq(caller(Editor).refusal(issue), Some(RoleNeeded))
  assert_eq(caller(Admin).refusal(issue), Some(RoleNeeded))
  assert_eq(caller(Owner).refusal(issue), None)
  assert_eq(caller(Viewer).refusal(Operator(List(reveal=false))), None)
  assert_eq(
    caller(Editor).refusal(Operator(List(reveal=true))),
    Some(RoleNeeded),
  )
  assert_eq(@core.Caller::Anyone.refusal(Doctor), Some(NoCredential))
  assert_eq(@core.here.refusal(Db(Export)), None)
  assert_eq(@core.here.who(), "local")
  for role in @core.Role::all() {
    assert_eq(@core.Role::parse(@help.Table::code(role)), Some(role))
  }
  assert_contract(issue, Owner, audited=true)
  let reveal = @core.Request::Operator(List(reveal=true))
  assert_contract(reveal, Owner, audited=true)
  assert_true(reveal.needs_audit())
  assert_eq(@core.Refusal::RoleNeeded.exit_code().get(), 28)
  assert_eq(@core.Refusal::RoleNeeded.status(), 403)
  assert_eq(@core.Refusal::PlanChanged.exit_code().get(), 32)
  assert_eq(@core.Refusal::NoCredential.status(), 401)
}

///|
test "inventory round trips" {
  for
    request in [
      @core.Request::Inventory(host=None),
      Inventory(host=Some("net/id")),
    ] {
    assert_eq(round_trip(request), request)
  }
  let answer = @core.Answer::Report(report="{\"nodes\":[]}")
  assert_eq(round_trip(answer), answer)
}

///|
test "management requests and answers round trip with scoped grants" {
  let grant : @core.Grant = {
    host: "net-a/self",
    duties: "dev,rex",
    peer: "net-a/peer",
  }
  let change : @core.Change = {
    host: grant.host,
    duties: grant.duties,
    reason: "setup",
    dry_run: false,
    confirm: Some("abc"),
    revision: None,
  }
  let enroll = @core.Request::Manage(change)
  assert_contract(enroll, Admin, audited=true)
  for
    request in [
      enroll,
      Manage({ ..change, duties: "", confirm: None, revision: Some("4"), }),
      Environment(user="ana"),
      Operator(
        Issue(operator="ana", role=User, grant~, contact="", dry_run=true),
      ),
    ] {
    assert_eq(round_trip(request), request)
    assert_eq(@core.validate(request), None)
  }
  for report in ["{\"management\":\"net-a/self\"}", "{\"environment\":\"ana\"}"] {
    let answer = @core.Answer::Report(report~)
    assert_eq(round_trip(answer), answer)
  }
  for duties in ["rex,rex", "dev,", "any", "dev,proxy,restart"] {
    assert_true(@core.validate(Manage({ ..change, duties, })) is Some(_))
  }
  for role in @core.Role::all() {
    assert_eq(role.admits(Owner), role == Owner)
  }
}

///|
test "network requests are viewer reads and preserve their JSON over transport" {
  let data = "{\"kind\":\"dockhand.observations\",\"version\":1,\"start_ms\":1,\"end_ms\":2,\"hosts\":[],\"samples\":[]}"
  for
    req in [
      @core.Request::Diagnose(peer="peer", side="b", relay_port=Some(65535)),
      Diagnose(peer="peer", side="a", relay_port=None),
      Replay(observations=data),
      Plan(paths=data),
      History({
        node: "test/peer",
        path: "direct",
        view: "raw",
        from_ms: 10L,
        to_ms: 30L,
        compare_ms: Some(1234567890123L),
      }),
    ] {
    assert_eq(round_trip(req), req)
    assert_contract(req, Viewer, audited=false)
    assert_eq(@core.validate(req), None)
  }
  let transfer = @core.Request::Throughput(
    node="net/peer",
    key="measure",
    confirm=Some("id"),
    dry_run=false,
  )
  assert_eq(round_trip(transfer), transfer)
  assert_contract(transfer, Owner, audited=true)
  let answer = @core.Answer::Diagnosis(
    report="{\"observations\":\{data},\"directions\":[],\"findings\":[]}",
  )
  assert_eq(round_trip(answer), answer)
}

///|
test "authenticated contents still require supported schema and canonical duties" {
  let sample : @core.Snapshot = {
    kind: "dockhand.backup",
    version: 1,
    schema: 2,
    duties: "dev",
    revision: 1L,
    cursor: 1L,
  }
  assert_eq(@core.snapshot_of(ToJson::to_json(sample)), Ok(sample))
  for
    (snapshot, code) in [
      ({ ..sample, schema: 1, }, 34),
      ({ ..sample, schema: @core.migrations.length() + 1, }, 34),
      ({ ..sample, version: 2, }, 34),
      ({ ..sample, kind: "foreign", }, 33),
      ({ ..sample, duties: "rex,dev", }, 14),
      ({ ..sample, duties: "unknown", }, 14),
      ({ ..sample, revision: 0L, }, 14),
      ({ ..sample, cursor: -1L, }, 14),
    ] {
    guard @core.snapshot_of(ToJson::to_json(snapshot)) is Err(answer) else {
      fail("invalid snapshot accepted")
    }
    assert_eq(answer.exit_code().get(), code)
  }
  guard ToJson::to_json(sample) is Object(fields) else { fail("not an object") }
  fields["host"] = "old/a"
  assert_true(@core.snapshot_of(Json::object(fields)) is Err(_))
}

///|
test "only owners review service writes and typed reports survive transport" {
  for (verb, _) in @core.service_verbs {
    let id = match verb {
      "check" => Some("rex")
      "recover" => Some("42")
      _ => None
    }
    let read = verb is ("check" | "status")
    let dry_run = !read && verb != "run"
    let req = @core.Request::Service(verb~, id~, confirm=None, dry_run~)
    assert_eq(round_trip(req), req)
    assert_eq(@core.validate(req), None)
    let role : @core.Role = if read { Viewer } else { Owner }
    assert_contract(
      req,
      role,
      audited=!read,
      preview=dry_run,
      job=verb == "check",
    )
  }
  for req in [@core.Request::Incidents(id=None), Incidents(id=Some("1"))] {
    assert_eq(round_trip(req), req)
    assert_contract(req, Viewer, audited=false)
  }
  for text in ["{\"incidents\":[]}", "{\"service\":\"check\"}"] {
    let answer = @core.Answer::Report(report=text)
    assert_eq(round_trip(answer), answer)
  }
  for (previous, n) in [(0, 1), (1, 2), (2, 3), (3, 3)] {
    assert_eq(@core.streak(previous, false), n)
    assert_eq(@core.streak(previous, true), 0)
  }
}

///|
test "service plans preserve a stop and offer undo only for reversible changes" {
  for verb in ["start", "stop", "upgrade"] {
    assert_eq(@core.target(verb, "absent"), None)
  }
  assert_eq(@core.target("uninstall", "absent"), Some("absent"))
  for
    (verb, before, after, undo) in [
      ("install", "absent", "running", "dockhand service uninstall"),
      ("stop", "running", "stopped", "dockhand service start"),
      ("start", "stopped", "running", "dockhand service stop"),
    ] {
    assert_eq(@core.target(verb, before), Some(after))
    assert_eq(@core.target(verb, after), Some(after))
    assert_eq(@core.recovery(verb, before, after), Ok(undo))
  }
  for
    (verb, before, after, reason) in [
      ("install", "stopped", "stopped", "Repair cannot recreate"),
      ("upgrade", "stopped", "stopped", "retires the previous service build"),
      ("uninstall", "running", "absent", "History remains"),
    ] {
    assert_eq(@core.target(verb, before), Some(after))
    assert_true(
      @core.recovery(verb, before, after) is Err(why) && why.contains(reason),
      msg=verb,
    )
  }
}

///|
test "Mac requests share strict labels and owner review across transports" {
  for verb in ["bootstrap", "check", "profile", "apply"] {
    let dry_run = verb == "apply"
    let name = if verb == "profile" { None } else { Some("desk-2") }
    let request = @core.Request::Mac(verb~, name~, confirm=None, dry_run~)
    assert_eq(round_trip(request), request)
    assert_eq(@core.validate(request), None)
    assert_contract(request, Owner, audited=dry_run, preview=dry_run)
  }
  for
    name in [
      "", "-a", "b-", "UP", "a b", "$(id)", "x\ny", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    ] {
    assert_true(
      @core.validate(
        Mac(verb="bootstrap", name=Some(name), confirm=None, dry_run=false),
      )
      is Some(_),
    )
  }
}

///|
test "only an owner may inspect Rex or confirm a specific interruption" {
  for (verb, _) in @core.rex_verbs {
    let write = !(verb is ("ls" | "inspect"))
    let req = @core.Request::Rex(
      verb~,
      force=write,
      confirm=None,
      dry_run=write,
    )
    assert_eq(round_trip(req), req)
    assert_contract(req, Owner, audited=write, preview=write)
    assert_eq(@core.validate(req), None)
    assert_true(
      @core.validate(Rex(verb~, force=true, confirm=Some("a"), dry_run=true))
      is Some(_),
    )
  }
  assert_false(@core.may_stop(false, false, true))
  assert_false(@core.may_stop(true, true, false))
  assert_true(@core.may_stop(true, true, true))
  assert_true(@core.may_stop(true, false, false))
  let response = @core.Answer::Report(report="{\"rex\":\"inspect\"}")
  assert_eq(round_trip(response), response)
}

///|
test "Rex sessions are the complete sorted list, or nothing is known of them" {
  fn row(id : String) -> Json {
    { "session_id": id, "secret": "x" }
  }
  let two : Json = { "sessions": [row("session:b"), row("session:a")] }
  assert_true(@core.rex_ids(two, 2) == ["session:a", "session:b"])
  assert_eq(@core.rex_ids({ "sessions": [] }, 0).length(), 0)
  for
    pair in (
      [
        (two, 3),
        ({ "sessions": null }, 0),
        ({ "sessions": [row("session:a"), row("session:a")] }, 2),
        ({ "sessions": [row("a")] }, 1),
        ({ "sessions": [row("session:a b")] }, 1),
        ({ "sessions": [{ "id": "session:a" }] }, 1),
      ] : Array[(Json, Int32)]) {
    let (rows, count) = pair
    let refused = (Some(@core.rex_ids(rows, count)) catch { _ => None }) is None
    assert_true(refused, msg=rows.stringify())
  }
}

///|
test "Rex acceptance checks every session and the new process independently of identity" {
  let old : @core.RexView = {
    manager: "agent",
    manager_pid: 10,
    pid: 10,
    socket: "verified",
    endpoint_hash: "local",
    instance: "old",
    host: "host",
    version: "1",
    network: "running",
    node: "a",
    pairing: "ready",
    sessions: ["one", "two"],
    connections: 0,
    programs: [],
  }
  let next = { ..old, instance: "new", pid: 11, manager_pid: 11, version: "2", }
  assert_true(next.replaces(old, "agent", "2"))
  assert_true(old.busy())
  let idle = { ..old, sessions: [], }
  assert_false(idle.busy())
  assert_true({ ..idle, connections: 1, }.busy())
  let programs = @core.rex_programs("12 11 task\n11 10 shell\n10 1 rex\n", 10)
  assert_true({ ..idle, programs, }.busy())
  assert_eq(programs.length(), 2)
  for
    bad in [
      { ..next, sessions: ["one", "other"], },
      { ..next, pid: 10, manager_pid: 10, },
      { ..next, instance: "old", },
      { ..next, host: "other", },
      { ..next, node: "b", },
      { ..next, socket: "mismatch", },
      { ..next, manager_pid: 12, },
      { ..next, connections: -1, },
      { ..next, version: "1", },
      { ..next, pairing: "unavailable", },
      { ..next, network: "disabled", },
      { ..next, endpoint_hash: "other", },
    ] {
    assert_false(bad.replaces(old, "agent", "2"))
  }
}

///|
test "MAP-E only accepts allocated UDP ports and owner requests round trip" {
  for (verb, _) in @core.mapping_verbs {
    let write = verb != "inspect"
    let req = @core.Request::Mapping(
      verb~,
      node="rex",
      port=if verb == "handoff" { Some("auto") } else { None },
      psid=None,
      confirm=None,
      dry_run=write,
    )
    assert_eq(round_trip(req), req)
    assert_contract(req, Owner, audited=write, preview=write)
    assert_eq(@core.validate(req), None)
  }
  assert_eq(@core.mapping_port(None, Some("0")), 61455)
  assert_eq(@core.mapping_port(None, Some("255")), 65535)
  assert_eq(@core.mapping_port(Some("4096"), Some("0")), 4096)
  assert_eq(@core.mapping_port(Some("62256"), Some("51")), 62256)
  for
    (port, set) in [
      ("62272", "51"),
      ("62255", "51"),
      ("831", "51"),
      ("65536", "0"),
      ("auto", "256"),
      ("auto", "-1"),
      ("1024", "64"),
      ("0", "0"),
    ] {
    assert_true(
      @core.validate(
        Mapping(
          verb="handoff",
          node="tailscale",
          port=Some(port),
          psid=Some(set),
          confirm=None,
          dry_run=false,
        ),
      )
      is Some(_),
    )
  }
  let answer = @core.Answer::Report(report="{\"mapping\":\"inspect\"}")
  assert_eq(round_trip(answer), answer)
}

///|
test "import requires an unprivileged port and handoff needs fresh gateway evidence" {
  fn observation(port : Json) -> Json {
    {
      "legacy": true,
      "result": "observing",
      "gateway_hash": "router",
      "internal": 4200,
      "mappings": [{ "external": port, "lease": 60 }],
    }
  }
  assert_eq(@core.import_binding(observation(1023)), None)
  guard @core.import_binding(observation(1024)) is Some(binding) else {
    fail("expected a binding at the first unprivileged port")
  }
  let missing_gateway : Json = {
    "legacy": false,
    "result": "missing",
    "mappings": [],
    "internal": 4200,
    "target": 1024,
  }
  assert_false(@core.can_handoff(binding, missing_gateway, true))
}

///|
test "account verbs round trip and refuse other roles and unsafe names" {
  for (verb, _) in @core.user_verbs {
    let c : @core.AccountCommand = {
      verb,
      name: "sample",
      keep_home: verb == "remove",
      confirm: None,
      port_base: if verb == "add" {
        Some(49000)
      } else {
        None
      },
      dry_run: false,
    }
    let request = @core.Request::Account(c)
    assert_eq(round_trip(request), request)
    assert_eq(@core.validate(request), None)
    assert_contract(request, Owner, audited=verb != "inspect")
    for
      name in [
        "", "x", "Sample", "test/id", "root", "-rf", "op_secret", "test;id",
      ] {
      assert_true(@core.validate(Account({ ..c, name, })) is Some(_))
    }
  }
  for base in [29900, 30001, 49001, 49100] {
    assert_false(@core.valid_base(base))
  }
}

///|
test "development requests keep owner review and reject credentials or ambiguous versions" {
  let src : @core.DevCommand = {
    verb: "source",
    name: "jq@1.7.1",
    templates: [],
    pins: [],
    url: "https://example.invalid/jq",
    sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    bytes: 401,
    cents: 1,
    proxy: false,
    download: 0,
    dry_run: false,
    confirm: Some("a1"),
  }
  let read = {
    ..src,
    verb: "catalog",
    name: "",
    url: "",
    sha256: "",
    bytes: 0,
    cents: 0,
    confirm: None,
  }
  for
    c in [
      src,
      read,
      { ..read, verb: "inspect", name: "sample", },
      { ..read, verb: "define", name: "base@2", pins: ["jq@1.7.1"], },
      {
        ..read,
        verb: "apply",
        name: "sample",
        templates: ["agent@1", "base@1"],
        proxy: true,
        download: 401,
        dry_run: true,
      },
    ] {
    let request = @core.Request::Dev(c)
    assert_eq(round_trip(request), request)
    assert_eq(@core.validate(request), None)
    assert_contract(
      request,
      Owner,
      audited=!(c.verb is ("catalog" | "inspect")),
      preview=c.dry_run,
    )
  }
  for
    url in [
      "https://u:p@example.invalid/jq", "https://example.invalid/jq?key=x", "http://example.invalid/jq",
      "file:///tmp/bin", "https://example.invalid/$HOME",
    ] {
    assert_true(@core.validate(Dev({ ..src, url, })) is Some(_))
  }
  for
    name in [
      "jq@", "jq@latest", "jq@../a", "jq@1.2-rc", "../../jq@1.7", "jq@1.0@2.0",
    ] {
    assert_true(@core.validate(Dev({ ..src, name, })) is Some(_), msg=name)
  }
  assert_true(@core.within_budget(401, 401))
  assert_false(@core.within_budget(401, 400))
  assert_false(@core.within_budget(0, 0))
}

///|
test "development downloads share one byte allowance across the observed pins" {
  fn tool(pin : String, bytes : Int32, cents : Int32) -> @core.Package {
    {
      pin,
      bytes,
      cents,
      url: "https://example.invalid/" + pin.replace(old="@", new="-"),
      sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    }
  }
  let jq = tool("jq@1.7.1", 400, 2)
  let node = tool("node@22.14.0", 600, 7)
  let packages = [jq, node]
  let probe : Json = {
    "state": "pending",
    "writable": true,
    "proxy": "off",
    "rows": Json::array(
      packages.map(pkg => {
        "pin": Json::string(pkg.pin),
        "step": "download",
        "observed": "",
        "cached": false,
        "login": "none",
      }),
    ),
  }
  assert_true(@core.observation(probe, [node, jq]) is None)
  guard @core.observation(probe, packages) is Some(seen) else {
    fail("expected the probe to match both pins")
  }
  let (plan, allowed, blocked) = seen.plan(packages, 999)
  assert_eq((allowed, blocked), ([jq.pin], "budget"))
  assert_true(
    plan
    is {
      "download_bytes": "1000",
      "estimated_cents": 9,
      "blocked": "budget",
      "tools": [{ "next": "download", .. }, { "next": "budget", .. }],
      ..
    },
  )
  let (_, allowed, blocked) = seen.plan(packages, 1000)
  assert_eq((allowed, blocked), ([jq.pin, node.pin], ""))
}

///|
test "report round trips and excludes arbitrary names and process details from aggregate usage" {
  let request = @core.Request::Report
  assert_eq(round_trip(request), request)
  let answer = @core.Answer::Report(
    report="{\"kind\":\"dockhand.report\",\"version\":1}",
  )
  assert_eq(round_trip(answer), answer)
  let (users, agents) = @core.process_usage(
    [
      {
        "uid": 603,
        "name": "codex",
        "user": "private",
        "cpu_percent": 120,
        "resident_bytes": 128,
      },
      {
        "uid": 603,
        "name": "private",
        "cpu_percent": null,
        "resident_bytes": 256,
      },
    ],
    false,
  )
  assert_eq(users, { "count": 1, "processes": 2 })
  assert_eq(agents, { "codex": 1 })
}

///|
test "Linux CPU excludes guest duplicates and rejects a counter reset" {
  let start = "cpu  10 10 10 10 10 10 10 10 1 1"
  let stop = "cpu  12 10 11 14 11 10 10 12 2 2"
  assert_eq(@core.linux_busy(start, stop), 50.0)
  assert_true((Some(@core.linux_busy(stop, start)) catch { _ => None }) is None)
}

///|
test "migration commands round trip and allow only owner review" {
  for (verb, _) in @core.migration_verbs {
    let c : @core.Migration = {
      verb,
      name: "sample",
      batch: "trip",
      sha256: if verb == "prepare" {
        "a".repeat(64)
      } else {
        ""
      },
      port_base: None,
      dry_run: false,
      confirm: None,
    }
    let req = @core.Request::Migrate(c)
    assert_eq(@core.validate(req), None)
    assert_eq(round_trip(req), req)
    let read = verb is ("compare" | "verify" | "handoff")
    assert_contract(req, Owner, audited=!read)
    for batch in ["", "../x", "bad;", "a b", "a".repeat(49)] {
      assert_true(@core.validate(Migrate({ ..c, batch, })) is Some(_))
    }
    assert_true(@core.validate(Migrate({ ..c, sha256: "wrong", })) is Some(_))
    assert_eq(@core.validate(Migrate({ ..c, dry_run: true, })) is Some(_), read)
  }
}

///|
test "home manifests reject unknown fields and invalid template revisions" {
  let c : @core.Migration = {
    verb: "import",
    name: "sample",
    batch: "move1",
    confirm: None,
    dry_run: false,
    sha256: "",
    port_base: None,
  }
  let sha = "b".repeat(64)
  let m : @core.Manifest = {
    kind: "dockhand.home",
    version: 1,
    name: c.name,
    batch: c.batch,
    origin: sha,
    account: sha,
    base: 31000,
    home: { files: 1L, bytes: 10L, hash: sha, },
    selection: { templates: ["web@1"], proxy: true, },
    pins: [["node@22.14.0"]],
  }
  let valid = ToJson::to_json(m)
  assert_true(c.manifest(valid) == m)
  for
    bad in [
      { ..m, kind: "other", },
      { ..m, version: 2, },
      { ..m, batch: "another", },
      { ..m, name: "other", },
      { ..m, pins: [["node@1.0", "node@2.0"]], },
      { ..m, pins: [["invalid"]], },
      { ..m, base: 1, },
    ] {
    assert_true(
      (Some(c.manifest(ToJson::to_json(bad))) catch { _ => None }) is None,
    )
  }
  guard valid is Object(fields) else { fail("manifest") }
  fields["extra"] = true
  assert_true((Some(c.manifest(valid)) catch { _ => None }) is None)
  for n in [-1, 0, 1500001] {
    assert_false(@core.within_budget(n, 1500000))
  }
  assert_true(@core.within_budget(1500000, 1500000))
}

///|
test "a request's contract names its preview and job" {
  let doctor = @core.Request::Doctor
  assert_contract(doctor, Viewer, audited=false)
  assert_false(doctor.needs_audit())
  assert_contract(
    Service(verb="check", id=None, confirm=None, dry_run=false),
    Viewer,
    audited=false,
  )
  let preview = @core.Request::Preflight(
    key="check",
    confirm=None,
    dry_run=true,
  )
  assert_contract(preview, Editor, audited=true, preview=true, job=true)
  assert_false(preview.needs_audit())
}

///|
test "validate rejects malformed service, operator, network, changes, preflight and job requests" {
  fn assert_usage(req : @core.Request, needle : String) -> Unit raise {
    guard @core.validate(req)
      is Some(Refused(error~, faults=[{ code: Usage, .. }])) else {
      fail("expected usage refusal for \{ToJson::to_json(req).stringify()}")
    }
    assert_true(error.contains(needle), msg=error)
  }
  let empty_grant : @core.Grant = { host: "", duties: "", peer: "", }
  // Service
  assert_usage(
    Service(verb="install", id=None, confirm=Some("p1"), dry_run=true),
    "dockhand service --help",
  )
  assert_usage(
    Service(verb="check", id=None, confirm=None, dry_run=false),
    "dockhand service --help",
  )
  assert_eq(
    @core.validate(
      Service(verb="check", id=Some("rex"), confirm=None, dry_run=false),
    ),
    None,
  )
  // Operator issue grant and contact
  assert_usage(
    Operator(
      Issue(
        operator="op1",
        role=Viewer,
        contact="",
        grant={ host: "net/self", duties: "dev", peer: "", },
        dry_run=false,
      ),
    ),
    "dockhand operator --help",
  )
  assert_usage(
    Operator(
      Issue(
        operator="op1",
        role=Owner,
        contact="not-an-email",
        grant=empty_grant,
        dry_run=false,
      ),
    ),
    "dockhand operator --help",
  )
  assert_eq(
    @core.validate(
      Operator(
        Issue(
          operator="op1",
          role=Owner,
          contact="op1@example.com",
          grant=empty_grant,
          dry_run=false,
        ),
      ),
    ),
    None,
  )
  // Throughput
  for
    bad in [
      @core.Request::Throughput(
        node="bad",
        key="k1",
        confirm=None,
        dry_run=false,
      ),
      Throughput(node="net/n1", key="bad key", confirm=None, dry_run=false),
      Throughput(node="net/n1", key="k1", confirm=Some("p1"), dry_run=true),
    ] {
    assert_usage(bad, "network throughput")
  }
  assert_eq(
    @core.validate(
      Throughput(node="net/n1", key="k1", confirm=None, dry_run=true),
    ),
    None,
  )
  // History
  let valid_history : @core.History = {
    node: "all",
    path: "all",
    view: "hourly",
    from_ms: 0L,
    to_ms: 3600000L,
    compare_ms: Some(3600000L),
  }
  assert_eq(@core.validate(History(valid_history)), None)
  for
    bad in [
      { ..valid_history, to_ms: 0L, },
      { ..valid_history, from_ms: 1000L, },
      { ..valid_history, node: "bad", },
      { ..valid_history, path: "bad", },
      { ..valid_history, view: "bad", },
    ] {
    assert_usage(History(bad), "network history")
  }
  // Diagnose
  for
    bad in [
      @core.Request::Diagnose(peer="   ", side="a", relay_port=None),
      Diagnose(peer="a".repeat(256), side="a", relay_port=None),
      Diagnose(peer="p1", side="c", relay_port=None),
      Diagnose(peer="p1", side="a", relay_port=Some(0)),
      Diagnose(peer="p1", side="b", relay_port=Some(65536)),
    ] {
    assert_usage(bad, "--relay-port")
  }
  assert_eq(
    @core.validate(Diagnose(peer="p1", side="b", relay_port=Some(65535))),
    None,
  )
  // Changes
  assert_usage(
    Changes(since=None, follow=false, change_kind=None, limit=0),
    "--limit",
  )
  assert_eq(
    @core.validate(Changes(since=None, follow=false, change_kind=None, limit=1)),
    None,
  )
  // Preflight key
  assert_usage(
    Preflight(key="bad key", confirm=None, dry_run=false),
    "preflight key",
  )
  // Operator name and credential ID
  assert_usage(
    Operator(
      Issue(
        operator="bad op",
        role=Owner,
        contact="",
        grant=empty_grant,
        dry_run=false,
      ),
    ),
    "operator name",
  )
  assert_usage(
    Operator(
      Revoke(operator="bad op", credential=None, confirm=None, dry_run=false),
    ),
    "operator name",
  )
  assert_usage(
    Operator(
      Revoke(
        operator="op1",
        credential=Some("bad cred"),
        confirm=None,
        dry_run=false,
      ),
    ),
    "credential ID",
  )
  assert_eq(
    @core.validate(
      Operator(
        Revoke(
          operator="op1",
          credential=Some("c1"),
          confirm=None,
          dry_run=false,
        ),
      ),
    ),
    None,
  )
  // Conflicting --confirm and --dry-run
  for
    bad in [
      @core.Request::Restore(
        archive="a",
        host="net/self",
        confirm=Some("p1"),
        dry_run=true,
      ),
      Preflight(key="k1", confirm=Some("p1"), dry_run=true),
      Job(Cancel(id="1", confirm=Some("p1"), dry_run=true)),
      Job(Resume(id="1", confirm=Some("p1"), dry_run=true)),
      Operator(
        Revoke(
          operator="op1",
          credential=None,
          confirm=Some("p1"),
          dry_run=true,
        ),
      ),
    ] {
    assert_usage(bad, "Remove --confirm for a dry run.")
  }
  // Job wait timeout bounds
  assert_usage(Job(Wait(id="1", timeout=Some(-1))), "2147483")
  assert_usage(Job(Wait(id="1", timeout=Some(2147484))), "2147483")
  assert_eq(@core.validate(Job(Wait(id="1", timeout=Some(0)))), None)
  assert_eq(@core.validate(Job(Wait(id="1", timeout=Some(2147483)))), None)
}

///|
test "an account change resumes only its pending verb and names its undo" {
  let add : @core.AccountCommand = {
    verb: "add",
    name: "sample",
    port_base: Some(49000),
    keep_home: false,
    dry_run: true,
    confirm: None,
  }
  let suspend = { ..add, verb: "suspend", port_base: None, }
  let reopen = { ..suspend, verb: "resume", }
  let remove = { ..suspend, verb: "remove", keep_home: true, }
  assert_eq(add.line(), "dockhand user add sample --port-base 49000")
  assert_eq(remove.line(), "dockhand user remove sample --keep-home")
  for
    (c, state, pending, want) in [
      (add, "absent", "", Some("active")),
      (add, "absent", "add", Some("active")),
      (add, "absent", "remove", None),
      (add, "removed", "", None),
      (reopen, "suspended", "", Some("active")),
      (reopen, "suspended", "remove", None),
      (reopen, "absent", "", None),
      (suspend, "active", "", Some("suspended")),
      (suspend, "absent", "", None),
      (remove, "suspended", "", Some("removed")),
      (remove, "active", "", None),
    ] {
    assert_eq(
      c.target(state, pending),
      want,
      msg="\{c.verb} from \{state}, pending \{pending}",
    )
  }
  for
    (c, undo, irreversible) in [
      (reopen, Json::string("dockhand user suspend sample"), None),
      (suspend, Json::string("dockhand user resume sample"), None),
      (add, Json::null(), Some("UID reservation")),
      (remove, Json::null(), Some("cannot be restored")),
    ] {
    let fields : Map[String, Json] = Map([])
    c.recovery(fields)
    assert_eq(fields.get("undo"), Some(undo))
    match (fields.get("irreversible"), irreversible) {
      (None, None) => ()
      (Some(String(why)), Some(part)) =>
        assert_true(why.contains(part), msg=why)
      _ => fail("wrong recovery for \{c.verb}")
    }
  }
}

///|
test "a stored tool receipt keeps only pins, versions and steps, and refuses a false one" {
  fn receipt(pin : String, observed : String, proxy : String) -> Json {
    {
      "state": "active",
      "writable": true,
      "proxy": Json::string(proxy),
      "rows": [
        {
          "pin": Json::string(pin),
          "observed": Json::string(observed),
          "step": "ready",
          "login": "authenticated",
          "cached": true,
          "extra": "private",
        },
      ],
    }
  }

  assert_eq(@core.tool_receipt(receipt("codex@1.2", "1.2", "off")), {
    "state": "active",
    "rows": [{ "pin": "codex@1.2", "observed": "1.2", "step": "ready" }],
  })
  for
    bad in [
      receipt("codex@1.2", "1.3", "off"),
      receipt("codex@1.2", "1.2", "private"),
      receipt("codex@unknown", "unknown", "off"),
    ] {
    let refused = try @core.tool_receipt(bad) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(refused, msg=bad.stringify())
  }
}
