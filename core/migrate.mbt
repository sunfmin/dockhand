///|
pub let migration_verbs : ReadOnlyArray[(String, String)] = [
  ("export", "Seal a snapshot on the source."),
  ("handoff", "Read the encrypted file location and checksum."),
  ("prepare", "Reserve a fresh destination account for this checksum."),
  ("import", "Resume copying into the reserved home."),
  ("compare", "Compare home data, permissions and development selection."),
  ("verify", "Check comparison, a live login and authorized Rex."),
  ("switch", "Recheck acceptance and enable local environment grants."),
  ("withdraw", "Close destination login and grants, keeping both homes."),
]

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Migration {
  verb : String
  name : String
  batch : String
  sha256 : String
  port_base : Int32?
  dry_run : Bool
  confirm : String?
}

///|
fn Migration::invalid(c : Migration) -> Answer? {
  let read = c.verb is ("handoff" | "compare" | "verify")
  if invalid_account(c.name) ||
    !migration_verbs.iter().any(v => v.0 == c.verb) ||
    !identifier(c.batch) ||
    c.batch.length() > 48 ||
    !c.batch.iter().all(x => x is ('a'..<='z' | '0'..<='9' | '-')) ||
    (if c.verb == "prepare" { !checksum(c.sha256) } else { c.sha256 != "" }) ||
    (c.port_base is Some(p) && (c.verb != "prepare" || !valid_base(p))) ||
    (read && c.dry_run) ||
    (c.confirm is Some(id) && (read || c.dry_run || !identifier(id))) {
    Some(
      Answer::usage(
        "Run dockhand migrate --help. Use a lowercase batch and give --sha256 only for prepare.",
      ),
    )
  } else {
    None
  }
}

///|
pub fn checksum(s : String) -> Bool {
  s.length() == 64 && s.iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
}

///|
pub fn Migration::line(c : Migration, verb? : String) -> String {
  "dockhand migrate " +
  verb.unwrap_or(c.verb) +
  " " +
  c.name +
  " --batch " +
  c.batch +
  (if c.sha256 != "" && verb is None { " --sha256 " + c.sha256 } else { "" }) +
  (if c.port_base is Some(p) && verb is None {
    " --port-base \{p}"
  } else {
    ""
  })
}

///|
#derive(Eq, ToJson, FromJson)
pub(all) struct Home {
  files : Int64
  bytes : Int64
  hash : String
}

///|
#derive(Eq, ToJson, FromJson)
pub(all) struct Manifest {
  kind : String
  version : Int32
  name : String
  batch : String
  origin : String
  account : String
  base : Int32
  home : Home
  selection : Selection
  pins : Array[Array[String]]
}

///|
pub fn Migration::manifest(c : Migration, data : Json) -> Manifest raise {
  let m : Manifest = @json.from_json(data)
  let s = m.selection
  guard data == ToJson::to_json(m) &&
    m.kind == "dockhand.home" &&
    m.version == 1 &&
    m.name == c.name &&
    m.batch == c.batch &&
    checksum(m.origin) &&
    checksum(m.account) &&
    valid_base(m.base) &&
    checksum(m.home.hash) &&
    m.home.bytes >= 0L &&
    m.home.files >= 0L &&
    s.templates.length() > 0 &&
    s.templates.length() <= 6 &&
    (if s.templates is ["none"] {
      !s.proxy && m.pins.is_empty()
    } else {
      s.templates.iter().all(t => versioned(t, template=true)) &&
      compose(s.templates) == Ok(s.templates) &&
      m.pins.length() == s.templates.length() &&
      m.pins
      .iter()
      .all(row => {
        row.length() > 0 &&
        row.length() <= 16 &&
        row.iter().all(p => versioned(p, template=false))
      }) &&
      compose(m.pins.flatten()) is Ok(_)
    }) else {
    fail("invalid manifest")
  }
  m
}

///|
pub fn valid_frame_size(
  n : Int32,
) -> Bool where {
  proof_ensure: result => result == (n > 0 && n <= 1500000),
} {
  n > 0 && n <= 1500000
}

///|
pub fn Migration::recovery(c : Migration, fields : Map[String, Json]) -> Unit {
  if c.verb == "switch" {
    fields["undo"] = Json::string(c.line(verb="withdraw"))
  } else {
    fields["undo"] = Json::null()
    fields["irreversible"] = if c.verb == "export" {
      "A transferred copy cannot be recalled. The source stays available."
    } else {
      "Imported files are retained. Withdraw to close access without deleting data."
    }
  }
}
