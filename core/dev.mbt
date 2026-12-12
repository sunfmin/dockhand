///|
pub let dev_verbs : ReadOnlyArray[(String, String)] = [
  ("catalog", "List available template revisions and registered packages."),
  ("define", "Add an immutable template revision."),
  ("source", "Register an approved tool archive."),
  ("apply", "Reconcile the complete selection for an active account."),
  ("inspect", "Read the last attempt and check live tools and proxy."),
]

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct DevCommand {
  verb : String
  name : String
  pins : Array[String]
  templates : Array[String]
  sha256 : String
  bytes : Int32
  url : String
  cents : Int32
  download : Int32
  proxy : Bool
  dry_run : Bool
  confirm : String?
}

///|
pub fn numeric_version(version : StringView) -> Bool {
  version.length() <= 40 &&
  version
  .split(".")
  .all(part => !part.is_empty() && part.iter().all(c => c is ('0'..<='9')))
}

///|
fn versioned(s : String, template~ : Bool) -> Bool {
  guard s.split("@").collect() is [key, version] && numeric_version(version) else {
    return false
  }
  if template {
    key is ("base" | "web" | "agent" | "go" | "rust" | "moonbit")
  } else {
    version.contains(".") &&
    key
    is ("jq"
    | "codex"
    | "node"
    | "go"
    | "rustc"
    | "moon"
    | "git"
    | "rg"
    | "cargo"
    | "npm"
    | "mihomo")
  }
}

///|
fn public_url(url : String) -> Bool {
  guard url.strip_prefix("https://") is Some(path) &&
    path.split("/").collect() is [host, file, ..] &&
    !file.is_empty() &&
    host.contains(".") &&
    !url.contains("op_") &&
    url.length() <= 512 else {
    return false
  }
  path
  .iter()
  .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.' | '/'))
}

///|
fn DevCommand::invalid(c : DevCommand) -> Answer? {
  let read = c.verb is ("catalog" | "inspect")
  let valid = match c.verb {
    "catalog" => c.name == ""
    "define" =>
      versioned(c.name, template=true) &&
      c.pins.length() > 0 &&
      c.pins.length() <= 16 &&
      c.pins.iter().all(p => versioned(p, template=false)) &&
      compose(c.pins) is Ok(_)
    "source" =>
      versioned(c.name, template=false) &&
      c.bytes > 0 &&
      c.bytes <= 1000000000 &&
      c.cents >= 0 &&
      c.cents <= 1000000 &&
      (if c.url == "" { c.cents == 0 } else { public_url(c.url) }) &&
      c.sha256.length() == 64 &&
      c.sha256.iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
    "apply" | "inspect" =>
      !invalid_account(c.name) &&
      (
        c.verb == "inspect" ||
        (
          c.download >= 0 &&
          c.templates.length() > 0 &&
          c.templates.length() <= 6 &&
          (
            (c.templates is ["none"] && !c.proxy && c.download == 0) ||
            (
              c.templates.iter().all(t => versioned(t, template=true)) &&
              compose(c.templates) is Ok(_)
            )
          )
        )
      )
    _ => false
  }
  if valid &&
    (c.verb == "define" || c.pins.is_empty()) &&
    (
      c.verb == "apply" ||
      (c.templates.is_empty() && !c.proxy && c.download == 0)
    ) &&
    (
      c.verb == "source" ||
      (c.url == "" && c.sha256 == "" && c.cents == 0 && c.bytes == 0)
    ) &&
    !(read && c.dry_run) &&
    !(c.confirm is Some(id) && (read || c.dry_run || !identifier(id))) {
    None
  } else {
    Some(
      Answer::usage(
        "Check the verb, exact versions, public source, size and review options in dockhand dev --help.",
      ),
    )
  }
}

///|
/// One executable name can resolve to exactly one pin.
pub fn compose(pins : Array[String]) -> Result[Array[String], String] {
  let seen = Map([])
  let out = []
  for pin in pins {
    guard pin.split("@").collect() is [key, _] else {
      return Err("Invalid pin")
    }
    let name = key.to_owned()
    if seen.get(name) is Some(other) {
      if other != pin {
        return Err("Version conflict between " + other + " and " + pin)
      }
    } else {
      seen[name] = pin
      out.push(pin)
    }
  }
  out.sort()
  Ok(out)
}

///|
pub fn within_budget(
  bytes : Int32,
  remaining : Int32,
) -> Bool where {
  proof_ensure: result => result == (bytes > 0 && bytes <= remaining),
} {
  bytes > 0 && bytes <= remaining
}

///|
pub fn DevCommand::line(c : DevCommand) -> String {
  let mut line = "dockhand dev " + c.verb + " " + c.name
  for pin in c.pins {
    line += " --pin " + pin
  }
  if c.verb == "apply" {
    line = Selection::{ templates: c.templates, proxy: c.proxy, }.apply_line(
      c.name,
    )
  }
  if c.download > 0 {
    line += " --download " + c.download.to_string()
  }
  if c.verb == "source" {
    line += " --sha256 " + c.sha256 + " --bytes " + c.bytes.to_string()
    if c.url != "" {
      line += " --url " + c.url + " --cents " + c.cents.to_string()
    }
  }
  line
}

///|
#derive(Eq, ToJson, FromJson)
pub(all) struct Package {
  pin : String
  bytes : Int32
  sha256 : String
  url : String
  cents : Int32
}

///|
#derive(Eq, ToJson, FromJson)
pub(all) struct Selection {
  templates : Array[String]
  proxy : Bool
}

///|
pub fn Selection::apply_line(self : Selection, name : String) -> String {
  let mut line = "dockhand dev apply " + name
  for t in self.templates {
    line += " --template " + t
  }
  if self.proxy {
    line += " --proxy"
  }
  line
}

///|
#derive(FromJson, ToJson)
pub struct ToolState {
  pin : String
  step : String
  observed : String
  cached : Bool
  login : String
}

///|
#derive(FromJson, ToJson)
pub struct Observation {
  state : String
  writable : Bool
  proxy : String
  rows : Array[ToolState]
}

///|
/// The child runs under a different identity. Keep its diagnostics out
/// of the owner store, even when they look like valid JSON.
pub fn observation(
  data : Json,
  packages : Array[Package],
) -> Observation? raise {
  let seen : Observation = @json.from_json(data)
  guard seen.rows.length() == packages.length() && seen.valid() else {
    return None
  }
  for i, row in seen.rows {
    if row.pin != packages[i].pin {
      return None
    }
  }
  Some(seen)
}

///|
fn Observation::valid(seen : Observation) -> Bool {
  guard seen.state
    is ("active" | "occupied" | "switch" | "pending" | "permission") &&
    seen.proxy is ("off" | "offline" | "listening") else {
    return false
  }
  for row in seen.rows {
    guard (row.step != "ready" || row.pin.has_suffix("@" + row.observed)) &&
      (seen.state != "active" || row.step == "ready") else {
      return false
    }
    guard row.step
      is ("ready"
      | "version"
      | "source"
      | "cache"
      | "checksum"
      | "unpack"
      | "install"
      | "download"
      | "proxy_download"
      | "proxy"
      | "permission") &&
      row.login is ("none" | "authenticated" | "handoff") &&
      (row.observed is ("" | "unknown") || numeric_version(row.observed[:])) else {
      return false
    }
  }
  true
}

///|
pub fn Observation::plan(
  self : Observation,
  packages : Array[Package],
  limit : Int32,
) -> (Json, Array[String], String) {
  let mut remaining = limit
  let mut cost = 0
  let mut bytes = 0L
  let downloads = []
  let tools : Array[Json] = []
  let mut blocked = match self.state {
    "occupied" => "occupied"
    "permission" => "permission"
    _ if !self.writable => "permission"
    _ => ""
  }
  for (row, pkg) in self.rows.iter().zip(packages.iter()) {
    let step = match row.step {
      "download" | "proxy" => {
        bytes += pkg.bytes.to_int64()
        cost += pkg.cents
        if row.step == "proxy" {
          "proxy"
        } else if within_budget(pkg.bytes, remaining) {
          downloads.push(pkg.pin)
          remaining -= pkg.bytes
          "download"
        } else {
          "budget"
        }
      }
      other => other
    }
    if !(step is ("ready" | "download" | "install")) {
      blocked = step
    }
    tools.push({
      "package": ToJson::to_json(pkg),
      "status": ToJson::to_json(row),
      "next": Json::string(step),
    })
  }
  let plan : Json = {
    "state": Json::string(self.state),
    "proxy": Json::string(self.proxy),
    "writable": Json::boolean(self.writable),
    "tools": Json::array(tools),
    "download_bytes": ToJson::to_json(bytes),
    "estimated_cents": ToJson::to_json(cost),
    "blocked": Json::string(blocked),
  }
  (plan, downloads, blocked)
}

///|
/// Keep the same allowlist as the installation boundary even when an older
/// store has extra fields. A report has no use for personal login state.
pub fn tool_receipt(data : Json) -> Json raise {
  let seen : Observation = @json.from_json(data)
  guard seen.valid() && seen.rows.all(row => versioned(row.pin, template=false)) else {
    fail("invalid result")
  }
  let rows : Array[Json] = seen.rows.map(row => {
    "pin": Json::string(row.pin),
    "observed": Json::string(row.observed),
    "step": Json::string(row.step),
  })
  { "state": Json::string(seen.state), "rows": Json::array(rows) }
}
