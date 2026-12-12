///|
/// Requests saved in jobs and sent over HTTP share one wire format.
pub const VERSION : Int32 = 1

///|
pub impl ToJson for Request with fn to_json(self) {
  Json::object(fields(self))
}

///|
/// A single vocabulary for saved jobs, HTTP and file input.
fn fields(self : Request) -> Map[String, Json] {
  let object = payload(self)
  object["kind"] = "dockhand.request"
  object["version"] = ToJson::to_json(VERSION)
  object
}

///|
fn[T : ToJson] tagged(command : String, value : T) -> Map[String, Json] {
  guard value.to_json() is Object(data) else {
    abort("expected command object")
  }
  data["command"] = Json::string(command)
  data
}

///|
fn payload(self : Request) -> Map[String, Json] {
  match self {
    Environment(user~) =>
      { "command": "environment", "user": Json::string(user) }
    Migrate(c) => tagged("migrate", c)
    Dev(c) => tagged("dev", c)
    Account(c) =>
      {
        "command": "user",
        "verb": Json::string(c.verb),
        "name": Json::string(c.name),
        "port_base": optional_json(c.port_base),
        "keep_home": Json::boolean(c.keep_home),
        "confirm": optional_json(c.confirm),
        "dry_run": Json::boolean(c.dry_run),
      }
    Manage(c) => {
      let fields : Map[String, Json] = {
        "command": if c.duties == "" {
          "unenroll"
        } else {
          "enroll"
        },
        "host": Json::string(c.host),
        "reason": Json::string(c.reason),
        "confirm": optional_json(c.confirm),
        "if_revision": optional_json(c.revision),
        "dry_run": Json::boolean(c.dry_run),
      }
      if c.duties != "" {
        fields["duties"] = Json::string(c.duties)
      }
      fields
    }
    Incidents(id=None) => { "command": "incidents" }
    Incidents(id=Some(id)) =>
      { "command": "inspect", "incident": Json::string(id) }
    RelayHost(h) =>
      {
        "command": "relay-host",
        "verb": Json::string(h.verb),
        "site": ToJson::to_json(h.site),
        "source": Json::string(h.source),
        "port": Json::string(h.port),
        "evidence": h.evidence.map(parsed).unwrap_or(Json::null()),
        "confirm": optional_json(h.confirm),
        "dry_run": Json::boolean(h.dry_run),
      }
    Relay(verb~, route~, confirm~, dry_run~) =>
      {
        "command": "relay",
        "verb": Json::string(verb),
        "route": ToJson::to_json(route),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Mac(verb~, name~, confirm~, dry_run~) =>
      {
        "command": "mac",
        "verb": Json::string(verb),
        "name": optional_json(name),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Mapping(verb~, node~, port~, psid~, confirm~, dry_run~) =>
      {
        "command": "mapping",
        "verb": Json::string(verb),
        "node": Json::string(node),
        "port": optional_json(port),
        "psid": optional_json(psid),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Rex(verb~, force~, confirm~, dry_run~) =>
      {
        "command": "rex",
        "verb": Json::string(verb),
        "force": Json::boolean(force),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Service(verb~, id~, confirm~, dry_run~) =>
      {
        "command": "service",
        "verb": Json::string(verb),
        "id": optional_json(id),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Inventory(host=None) => { "command": "ls" }
    Inventory(host=Some(host)) =>
      { "command": "inspect", "host": Json::string(host) }
    Legacy => { "command": "legacy" }
    Report => { "command": "report" }
    Doctor => { "command": "doctor" }
    Throughput(node~, key~, confirm~, dry_run~) =>
      {
        "command": "network",
        "verb": "throughput",
        "node": Json::string(node),
        "key": Json::string(key),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    History(q) =>
      {
        "command": "network",
        "verb": "history",
        "node": Json::string(q.node),
        "path": Json::string(q.path),
        "view": Json::string(q.view),
        "from_ms": ToJson::to_json(q.from_ms),
        "to_ms": ToJson::to_json(q.to_ms),
        "compare_ms": optional_json(q.compare_ms),
      }
    Diagnose(peer~, side~, relay_port~) =>
      {
        "command": "network",
        "verb": "diagnose",
        "peer": Json::string(peer),
        "side": Json::string(side),
        "relay_port": optional_json(relay_port),
      }
    Plan(paths~) =>
      { "command": "network", "verb": "plan", "paths": parsed(paths) }
    Replay(observations~) =>
      {
        "command": "network",
        "verb": "replay",
        "observations": parsed(observations),
      }
    Changes(since~, follow~, change_kind~, limit~) =>
      {
        "command": "changes",
        "since": optional_json(since),
        "change_kind": optional_json(change_kind),
        "limit": ToJson::to_json(limit),
        "follow": Json::boolean(follow),
      }
    Backup(host~, rollback~) =>
      {
        "command": "backup",
        "host": optional_json(host),
        "rollback": optional_json(rollback),
      }
    Verify(archive~) => { "command": "verify", "archive": parsed(archive) }
    Restore(archive~, host~, confirm~, dry_run~) =>
      {
        "command": "restore",
        "archive": parsed(archive),
        "host": Json::string(host),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Db(Export) => { "command": "db", "verb": "export" }
    Preflight(key~, confirm~, dry_run~) =>
      {
        "command": "preflight",
        "key": Json::string(key),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Job(List) => { "command": "job", "verb": "list" }
    Job(Show(id~)) =>
      { "command": "job", "verb": "show", "id": Json::string(id) }
    Job(Follow(id~)) =>
      { "command": "job", "verb": "follow", "id": Json::string(id) }
    Job(Wait(id~, timeout~)) =>
      {
        "command": "job",
        "verb": "wait",
        "id": Json::string(id),
        "timeout": optional_json(timeout),
      }
    Job(Cancel(id~, confirm~, dry_run~)) =>
      {
        "command": "job",
        "verb": "cancel",
        "id": Json::string(id),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Job(Resume(id~, confirm~, dry_run~)) =>
      {
        "command": "job",
        "verb": "resume",
        "id": Json::string(id),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Operator(Issue(operator~, role~, contact~, grant~, dry_run~)) =>
      {
        "command": "operator",
        "verb": "issue",
        "operator": Json::string(operator),
        "role": ToJson::to_json(role),
        "contact": Json::string(contact),
        "host": Json::string(grant.host),
        "duties": Json::string(grant.duties),
        "peer": Json::string(grant.peer),
        "dry_run": Json::boolean(dry_run),
      }
    Operator(Revoke(operator~, credential~, confirm~, dry_run~)) =>
      {
        "command": "operator",
        "verb": "revoke",
        "operator": Json::string(operator),
        "credential": optional_json(credential),
        "confirm": optional_json(confirm),
        "dry_run": Json::boolean(dry_run),
      }
    Operator(List(reveal~)) =>
      { "command": "operator", "verb": "list", "reveal": Json::boolean(reveal) }
  }
}

///|
pub impl @json.FromJson for Request with fn from_json(json, path) {
  match request(json) {
    Ok(request) => request
    Err(_) => raise path.error("invalid versioned request")
  }
}

///|
/// Decode only the fields of the selected verb. Checking supplied values
/// against the encoder also rejects flags of the wrong type and lossy casts.
pub fn request(json : Json) -> Result[Request, Answer] {
  let fix = "Run dockhand help api and send one dockhand.request version \{VERSION} object."
  guard json is Object(object) else {
    return Err(Answer::refuse(BadInput, "Expected a JSON object.", fix))
  }
  if object.get("kind") != Some(Json::string("dockhand.request")) {
    return Err(Answer::refuse(UnknownKind, "Unrecognized request kind.", fix))
  }
  if object.get("version") != Some(ToJson::to_json(VERSION)) {
    return Err(
      Answer::refuse(UnknownVersion, "Unsupported request version.", fix),
    )
  }
  let request = decode(object) catch {
    _ =>
      return Err(
        Answer::refuse(
          BadInput,
          "Missing or invalid command, verb or field.",
          fix,
        ),
      )
  }
  let expected = fields(request)
  for key, value in object {
    guard expected.get(key) is Some(field) else {
      return Err(Answer::refuse(UnknownField, "Unknown request field.", fix))
    }
    if field != value {
      return Err(Answer::refuse(BadInput, "Invalid value for \{key}.", fix))
    }
  }
  Ok(request)
}

///|
fn decode(object : Map[String, Json]) -> Request raise {
  guard object.get("command") is Some(String(command)) else {
    fail("a request names its command")
  }
  match command {
    "migrate" if object.get("verb") is Some(String(verb)) &&
      migration_verbs.iter().any(v => v.0 == verb) =>
      Migrate(@json.from_json(Json::object(object)))
    "dev" if object.get("verb") is Some(String(verb)) &&
      dev_verbs.iter().any(v => v.0 == verb) =>
      Dev(@json.from_json(Json::object(object)))
    "user" if object.get("verb") is Some(String(verb)) &&
      user_verbs.iter().any(v => v.0 == verb) &&
      object.get("name") is Some(String(name)) =>
      Account({
        verb,
        name,
        port_base: optional_from(object.get("port_base")),
        keep_home: object.get("keep_home") is Some(True),
        confirm: optional_from(object.get("confirm")),
        dry_run: object.get("dry_run") is Some(True),
      })
    "environment" if object.get("user") is Some(String(user)) =>
      Environment(user~)
    "enroll" | "unenroll" if object.get("host") is Some(String(host)) &&
      object.get("reason") is Some(String(reason)) =>
      Manage({
        host,
        reason,
        duties: if command == "unenroll" {
          ""
        } else {
          guard object.get("duties") is Some(String(d)) && d != "" else {
            fail("expected duties")
          }
          d
        },
        confirm: optional_from(object.get("confirm")),
        revision: optional_from(object.get("if_revision")),
        dry_run: object.get("dry_run") is Some(True),
      })
    "incidents" => Incidents(id=None)
    "inspect" if object.get("incident") is Some(String(id)) =>
      Incidents(id=Some(id))
    "relay-host" if object.get("verb") is Some(String(verb)) => {
      fn arg(key) -> String raise {
        optional_from(object.get(key)).unwrap_or("")
      }
      RelayHost({
        verb,
        site: optional_from(object.get("site")).unwrap_or({
          provider: "",
          public_ip: "",
          peer: "",
          region: "",
          instance: "",
        }),
        port: arg("port"),
        source: arg("source"),
        evidence: match object.get("evidence") {
          None | Some(Null) => None
          Some(data) => Some(data.stringify())
        },
        confirm: optional_from(object.get("confirm")),
        dry_run: object.get("dry_run") is Some(True),
      })
    }
    "relay" if object.get("verb") is Some(String(verb)) &&
      object.get("route") is Some(data) =>
      Relay(
        verb~,
        route=@json.from_json(data),
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "mac" if object.get("verb") is Some(String(verb)) =>
      Mac(
        verb~,
        name=optional_from(object.get("name")),
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "mapping" if object.get("verb") is Some(String(verb)) &&
      object.get("node") is Some(String(node)) =>
      Mapping(
        verb~,
        node~,
        port=optional_from(object.get("port")),
        psid=optional_from(object.get("psid")),
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "rex" if object.get("verb") is Some(String(verb)) &&
      rex_verbs.iter().any(entry => entry.0 == verb) =>
      Rex(
        verb~,
        force=object.get("force") is Some(True),
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "service" if object.get("verb") is Some(String(verb)) && service_verb(verb) =>
      Service(
        verb~,
        id=optional_from(object.get("id")),
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "ls" => Inventory(host=None)
    "inspect" if object.get("host") is Some(String(host)) =>
      Inventory(host=Some(host))
    "legacy" => Legacy
    "report" => Report
    "doctor" => Doctor
    "network" if object.get("verb") is Some(String("throughput")) &&
      object.get("node") is Some(String(node)) &&
      object.get("key") is Some(String(key)) =>
      Throughput(
        node~,
        key~,
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "network" if object.get("verb") is Some(String("history")) &&
      object.get("node") is Some(String(node)) &&
      object.get("from_ms") is Some(a) &&
      object.get("to_ms") is Some(b) =>
      History({
        node,
        path: optional_from(object.get("path")).unwrap_or("all"),
        view: optional_from(object.get("view")).unwrap_or("raw"),
        from_ms: @json.from_json(a),
        to_ms: @json.from_json(b),
        compare_ms: optional_from(object.get("compare_ms")),
      })
    "network" if object.get("verb") is Some(String("diagnose")) &&
      object.get("peer") is Some(String(peer)) =>
      Diagnose(
        peer~,
        side=optional_from(object.get("side")).unwrap_or("a"),
        relay_port=optional_from(object.get("relay_port")),
      )
    "network" if object.get("verb") is Some(String("plan")) &&
      object.get("paths") is Some(data) => Plan(paths=data.stringify())
    "network" if object.get("verb") is Some(String("replay")) &&
      object.get("observations") is Some(data) =>
      Replay(observations=data.stringify())
    "changes" =>
      Changes(
        since=optional_from(object.get("since")),
        change_kind=optional_from(object.get("change_kind")),
        limit=optional_from(object.get("limit")).unwrap_or(PAGE_SIZE),
        follow=object.get("follow") is Some(True),
      )
    "backup" =>
      Backup(
        host=optional_from(object.get("host")),
        rollback=optional_from(object.get("rollback")),
      )
    "verify" if object.get("archive") is Some(data) =>
      Verify(archive=data.stringify())
    "restore" if object.get("archive") is Some(data) &&
      object.get("host") is Some(String(host)) =>
      Restore(
        archive=data.stringify(),
        host~,
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "db" if object.get("verb") is Some(String("export")) => Db(Export)
    "preflight" if object.get("key") is Some(String(key)) =>
      Preflight(
        key~,
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "job" if object.get("verb") is Some(String(verb)) =>
      Job(job_verb(verb, object))
    "operator" if object.get("verb") is Some(String(verb)) =>
      Operator(operator_verb(verb, object))
    _ => fail("no command `\{command}`")
  }
}

///|
/// The verb `verb` of `job`, its id and timeout read from `object`.
fn job_verb(verb : String, object : Map[String, Json]) -> JobVerb raise {
  if verb == "list" {
    return List
  }
  guard object.get("id") is Some(String(id)) else {
    fail("`job \{verb}` names a job's `id`")
  }
  match verb {
    "show" => Show(id~)
    "wait" => Wait(id~, timeout=optional_from(object.get("timeout")))
    "follow" => Follow(id~)
    "cancel" =>
      Cancel(
        id~,
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    "resume" =>
      Resume(
        id~,
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    _ => fail("no verb `job \{verb}`")
  }
}

///|
fn grant_of(object : Map[String, Json]) -> Grant raise @json.JsonDecodeError {
  {
    host: optional_from(object.get("host")).unwrap_or(""),
    duties: optional_from(object.get("duties")).unwrap_or(""),
    peer: optional_from(object.get("peer")).unwrap_or(""),
  }
}

///|
/// The verb `verb` of `operator`, its fields read from `object`; a flag left
/// out is false, an optional field left out `None`.
fn operator_verb(
  verb : String,
  object : Map[String, Json],
) -> OperatorVerb raise {
  if verb == "list" {
    return List(reveal=object.get("reveal") is Some(True))
  }
  guard object.get("operator") is Some(String(operator)) else {
    fail("`operator \{verb}` names its `operator`")
  }
  match (verb, object.get("role"), object.get("contact")) {
    ("issue", Some(role), contact) =>
      Issue(
        operator~,
        role=@json.from_json(role),
        grant=grant_of(object),
        contact=match contact {
          Some(String(contact)) => contact
          _ => ""
        },
        dry_run=object.get("dry_run") is Some(True),
      )
    ("revoke", _, _) =>
      Revoke(
        operator~,
        credential=optional_from(object.get("credential")),
        confirm=optional_from(object.get("confirm")),
        dry_run=object.get("dry_run") is Some(True),
      )
    _ => fail("`operator \{verb}` is no verb, or `issue` names no `role`")
  }
}

///|
pub impl ToJson for Role with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Role with fn from_json(json, path) {
  guard json is String(code) && Role::parse(code) is Some(role) else {
    raise path.error(
      "a role is one of \{Role::all().map(role => @help.Table::code(role)).join(", ")}",
    )
  }
  role
}

///|
/// Masked, a personal field keeps its first character alone; revealed, it
/// is whole. Read back, it is what was sent.
pub impl ToJson for Personal with fn to_json(self) {
  if self.revealed || self.text == "" {
    Json::string(self.text)
  } else {
    Json::string(self.text[:1].to_owned() + "***")
  }
}

///|
pub impl @json.FromJson for Personal with fn from_json(json, path) {
  guard json is String(text) else { raise path.error("a field is a string") }
  { text, revealed: true, }
}

///|
pub impl ToJson for Listed with fn to_json(self) {
  let fields : Map[String, Json] = {
    "credential": Json::string(self.credential),
    "operator": Json::string(self.operator),
    "role": ToJson::to_json(self.role),
    "contact": ToJson::to_json(self.contact),
    "issued": Json::number(self.issued.to_double()),
  }
  if self.grant != unscoped {
    fields["host"] = Json::string(self.grant.host)
    fields["duties"] = Json::string(self.grant.duties)
    fields["peer"] = Json::string(self.grant.peer)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for Listed with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("credential") is Some(String(credential)) &&
    object.get("operator") is Some(String(operator)) &&
    object.get("role") is Some(role) &&
    object.get("contact") is Some(contact) &&
    object.get("issued") is Some(Number(issued, ..)) else {
    raise path.error(
      "a credential is `{\"credential\", \"operator\", \"role\", \"contact\", \"issued\"}`",
    )
  }
  {
    credential,
    operator,
    role: @json.from_json(role, path~),
    grant: grant_of(object),
    contact: @json.from_json(contact, path~),
    issued: issued.to_int64(),
  }
}

///|
pub impl ToJson for Finding with fn to_json(self) {
  { "finding": ToJson::to_json(self.finding), "fix": ToJson::to_json(self.fix) }
}

///|
pub impl @json.FromJson for Finding with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("finding") is Some(String(finding)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a finding is `{\"finding\", \"fix\"}`")
  }
  { finding, fix, }
}

///|
pub impl ToJson for Refusal with fn to_json(self) {
  Json::string(@help.Table::code(self))
}

///|
pub impl @json.FromJson for Refusal with fn from_json(json, path) {
  guard json is String(code) else { raise path.error("a code is a string") }
  match
    Refusal::all().search_by(refusal => @help.Table::code(refusal) == code) {
    Some(i) => Refusal::all()[i]
    None => raise path.error("no refusal `\{code}`")
  }
}

///|
pub impl ToJson for Fault with fn to_json(self) {
  {
    "code": ToJson::to_json(self.code),
    "message": ToJson::to_json(self.message),
    "fix": ToJson::to_json(self.fix),
  }
}

///|
pub impl @json.FromJson for Fault with fn from_json(json, path) {
  guard json is Object(object) &&
    object.get("code") is Some(code) &&
    object.get("message") is Some(String(message)) &&
    object.get("fix") is Some(String(fix)) else {
    raise path.error("a fault is `{\"code\", \"message\", \"fix\"}`")
  }
  { code: @json.from_json(code, path~), message, fix, }
}

///|
/// An answer prints its fields alone, with no tag naming it.
pub impl ToJson for Answer with fn to_json(self) {
  match self {
    Report(report~) | Diagnosis(report~) => parsed(report)
    Doctor(findings~) => { "findings": ToJson::to_json(findings) }
    Serving(url~) => { "serving": ToJson::to_json(url) }
    Changes(changes~, cursor~) =>
      {
        "changes": ToJson::to_json(changes.map(parsed)),
        "cursor": ToJson::to_json(cursor),
      }
    Exported(store~) => parsed(store)
    Queued(job~, changed=false) =>
      { "job": Json::string(job), "changed": false }
    Queued(job~, changed=true) =>
      {
        "job": Json::string(job),
        "changed": true,
        "status": "queued",
        "undo": Json::null(),
        "irreversible": "The check may already have run. Its job history is retained.",
      }
    JobState(state~) => parsed(state)
    TimedOut(state~) =>
      match parsed(state) {
        Object(fields) => {
          fields["timed_out"] = Json::boolean(true)
          Json::object(fields)
        }
        state => state
      }
    Jobs(jobs~) => { "jobs": ToJson::to_json(jobs.map(parsed)) }
    Existing(operator~, role~, credential~) =>
      {
        "operator": Json::string(operator),
        "role": ToJson::to_json(role),
        "credential": Json::string(credential),
        "changed": false,
      }
    Issued(operator~, role~, credential~, token~) =>
      {
        "operator": Json::string(operator),
        "role": ToJson::to_json(role),
        "credential": Json::string(credential),
        "token": optional_json(token),
        "changed": Json::boolean(true),
        "undo": [
          Json::string(
            "\{binary} operator revoke --operator \{operator} --credential \{credential}",
          ),
        ],
      }
    Credentials(credentials~) => { "credentials": ToJson::to_json(credentials) }
    Planned(plan~, plan_id~, plan_expires~, confirm~) =>
      {
        "plan": Json::string(plan),
        "plan_id": Json::string(plan_id),
        "plan_expires": Json::number(plan_expires.to_double()),
        "confirm": Json::string(confirm),
        "changed": Json::boolean(false),
      }
    Revoked(changed=false, credentials~) =>
      { "changed": false, "credentials": ToJson::to_json(credentials) }
    Revoked(changed=true, credentials~) =>
      {
        "changed": Json::boolean(true),
        "credentials": Json::number(credentials.to_double()),
        "undo": Json::null(),
        "irreversible": "An ended credential cannot be reused. Issue a new one.",
      }
    Refused(error~, faults~) =>
      { "error": ToJson::to_json(error), "faults": ToJson::to_json(faults) }
  }
}

///|
/// Reads the first variant whose fields fit.
pub impl @json.FromJson for Answer with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("an answer is an object")
  }
  if object.get("kind")
    is Some(
      String("dockhand.report" | "dockhand.path_plan" | "dockhand.backup"),
    ) ||
    object.contains("legacy") ||
    object.contains("verified") ||
    object.contains("incidents") ||
    object.contains("relay_host") ||
    object.contains("relay") ||
    object.contains("mac") ||
    (object.contains("rows") && object.contains("summary")) ||
    (
      object.contains("node") &&
      object.contains("key") &&
      object.contains("changed")
    ) ||
    object.get("mapping") is Some(String(_)) ||
    object.get("user") is Some(String(_)) ||
    object.get("migrate") is Some(String(_)) ||
    object.get("dev") is Some(String(_)) ||
    object.get("rex") is Some(String(_)) ||
    object.contains("service") ||
    object.contains("management") ||
    object.contains("environment") ||
    object.get("nodes") is Some(Array(_)) {
    Report(report=json.stringify())
  } else if object.get("observations") is Some(Object(_)) &&
    object.get("directions") is Some(Array(_)) {
    Diagnosis(report=json.stringify())
  } else if object.get("findings") is Some(findings) {
    Doctor(findings=@json.from_json(findings, path~))
  } else if object.get("serving") is Some(String(url)) {
    Serving(url~)
  } else if object.get("changes") is Some(Array(changes)) &&
    object.get("cursor") is Some(String(cursor)) {
    Changes(
      changes=FixedArray::from_array(changes.map(change => change.stringify())),
      cursor~,
    )
  } else if object.get("version") is Some(_) && object.get("tables") is Some(_) {
    Exported(store=json.stringify())
  } else if object.get("jobs") is Some(Array(jobs)) {
    Jobs(jobs=FixedArray::from_array(jobs.map(job => job.stringify())))
  } else if object.get("job") is Some(String(_)) &&
    object.get("command") is Some(_) {
    if object.get("timed_out") is Some(True) {
      let state = object.copy()
      state.remove("timed_out")
      TimedOut(state=Json::object(state).stringify())
    } else {
      JobState(state=json.stringify())
    }
  } else if object.get("job") is Some(String(job)) &&
    object.get("changed") is Some(changed) {
    Queued(job~, changed=changed is True)
  } else if object.get("changed") is Some(False) &&
    object.get("operator") is Some(String(operator)) &&
    object.get("credential") is Some(String(credential)) &&
    object.get("role") is Some(role) {
    Existing(operator~, credential~, role=@json.from_json(role, path~))
  } else if object.get("token") is Some(token) &&
    object.get("credential") is Some(String(credential)) &&
    object.get("operator") is Some(String(operator)) &&
    object.get("role") is Some(role) {
    Issued(
      operator~,
      role=@json.from_json(role, path~),
      credential~,
      token=optional_from(Some(token), path~),
    )
  } else if object.get("credentials") is Some(Array(_) as credentials) {
    Credentials(credentials=@json.from_json(credentials, path~))
  } else if object.get("plan_id") is Some(String(plan_id)) &&
    object.get("plan") is Some(String(plan)) &&
    object.get("plan_expires") is Some(Number(plan_expires, ..)) &&
    object.get("confirm") is Some(String(confirm)) {
    Planned(plan~, plan_id~, plan_expires=plan_expires.to_int64(), confirm~)
  } else if object.get("changed") is Some(changed) &&
    object.get("credentials") is Some(Number(credentials, ..)) {
    Revoked(changed=changed is True, credentials=credentials.to_int())
  } else if object.get("error") is Some(String(error)) &&
    object.get("faults") is Some(faults) {
    Refused(error~, faults=@json.from_json(faults, path~))
  } else {
    raise path.error("no answer has these fields")
  }
}

///|
/// An optional field, as JSON: its value, or `null`. `ToJson::to_json` on
/// the option itself writes MoonBit's own form, an array: `[4]`, `[]`.
pub fn[T : ToJson] optional_json(value : T?) -> Json {
  match value {
    Some(value) => ToJson::to_json(value)
    None => Json::null()
  }
}

///|
/// An optional field read back from `optional_json`: its value, or `None`
/// for `null` or no field at all. `json` is the object's field, as `get`
/// answers it.
pub fn[T : @json.FromJson] optional_from(
  json : Json?,
  path? : @json.JsonPath,
) -> T? raise @json.JsonDecodeError {
  match json {
    None | Some(Null) => None
    Some(json) => Some(@json.from_json(json, path?))
  }
}

///|
/// A JSON text the store answered, as JSON again; a text that is not JSON
/// stays a string.
fn parsed(text : String) -> Json {
  @json.parse(text) catch {
    _ => Json::string(text)
  }
}
