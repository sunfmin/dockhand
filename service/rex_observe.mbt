///|
const REX_LABEL = "org.dockhand.rex"

///|
let rex_status_args : Array[String] = [
  "--autostart=false", "--timeout", "1s", "server", "status", "--json",
]

///|
fn digest(bytes : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
fn safe_rex_field(value : String) -> String raise {
  guard value.length() > 0 &&
    value.length() <= 128 &&
    value
    .iter()
    .all(c => c is ('0'..<='9' | 'a'..<='z' | 'A'..<='Z' | '.' | '-' | '+')) else {
    fail("invalid field")
  }
  value
}

///|
/// A read that decides a change runs once, so a late answer on a busy host
/// would refuse the change or roll it back. Allow it more than a quick probe.
async fn rex_probe(
  program : String,
  args : Array[String],
  distinguish_absence? : Bool,
) -> Result[String, String] {
  inspect_local(program, args, distinguish_absence?, timeout_ms=READ_MS)
}

///|
async fn rex_read(program : String, args : Array[String]) -> String {
  match rex_probe(program, args) {
    Ok(text) => text
    Err(reason) => {
      let name = program.split("/").last().unwrap_or("")
      fail("\{name} \{args.join(" ")}: \{reason}")
    }
  }
}

///|
async fn Manager::rex_json(self : Manager, args : Array[String]) -> Json {
  @json.parse(
    rex_read(
      self.rex_cli,
      ["--autostart=false", "--timeout", "1s", ..args, "--json"],
    ),
  )
}

///|
fn Manager::rex_dir(self : Manager, v : @core.RexView) -> String {
  self.home +
  (if self.mac { "/Library/Application Support" } else { "/.local/state" }) +
  "/rex/servers/" +
  v.endpoint_hash
}

///|
fn Manager::rex_socket(self : Manager) -> String {
  self.home + "/Library/Application Support/rex/server.sock"
}

///|
/// Only associate a desktop job with the process that actually answers.
async fn Manager::owner(self : Manager, pid : Int32) -> (String, Int32) {
  if self.mac {
    let jobs = rex_read("launchctl", ["list"])
    let mut native = ""
    for line in jobs.split("\n") {
      let parts = line
        .replace_all(old="\t", new=" ")
        .split(" ")
        .filter(w => w != "")
        .collect()
      if parts is [p, _, label] {
        if label == REX_LABEL[:] {
          return (REX_LABEL, if p == "-" { 0 } else { @string.parse_int(p) })
        }
        if pid > 0 &&
          p == "\{pid}" &&
          label.has_prefix("com.superlogical.rex.server.") {
          native = safe_rex_field(label.to_owned())
        }
      }
    }
    if native != "" {
      return (native, pid)
    }
    return ("", 0)
  }
  let output = rex_read("systemctl", [
    "--user",
    "show",
    "--property=MainPID",
    REX_LABEL + ".service",
  ])
  guard output.trim().strip_prefix("MainPID=") is Some(p) else {
    fail("manager unavailable")
  }
  let main = @string.parse_int(p)
  (if main > 0 { REX_LABEL } else { "" }, main)
}

///|
async fn Manager::observe_rex(
  self : Manager,
  initial? : Result[String, String],
) -> @core.RexView {
  let status = match initial {
    Some(result) => result
    None => rex_probe(self.rex_cli, rex_status_args, distinguish_absence=true)
  }
  let (_, process) = @network.rex_status(status)
  let pid = process.unwrap_or(0)
  let (manager, manager_pid) = self.owner(pid) catch { _ => ("unknown", -1) }
  let empty : @core.RexView = {
    manager,
    manager_pid,
    pid,
    endpoint_hash: "",
    socket: "unknown",
    instance: "",
    host: "",
    version: "",
    network: "unknown",
    node: "",
    pairing: "unknown",
    sessions: [],
    connections: -1,
    programs: [],
  }
  guard status is Ok(text) &&
    pid > 0 &&
    @json.parse(text)
    is {
      "endpoint": String(endpoint),
      "instance_id": String(instance),
      "host_id": String(host),
      "rex_version": String(version),
      "session_count": Number(count, ..),
      "tailscale": ts,
      ..
    } else {
    if status is Err("absent") &&
      manager_pid == 0 &&
      (!self.mac || !@fs.exists(self.rex_socket())) {
      return { ..empty, socket: "absent", connections: 0, }
    }
    return empty
  }
  let socket = endpoint.replace_all(old="%20", new=" ")
  guard socket.strip_prefix("unix://") is Some(path) && path.has_prefix("/") else {
    return empty
  }
  let name = "n" + path.to_owned()
  let bound = (!self.mac || path == self.rex_socket()[:]) &&
    rex_probe("lsof", [
      "-nP",
      "-a",
      "-u",
      "\{uid()}",
      "-p",
      "\{pid}",
      "-U",
      "-Fn",
    ])
    is Ok(sockets) &&
    sockets.has_prefix("p\{pid}\n") &&
    sockets
    .split("\n")
    .any(line => {
      line == name || (!self.mac && line.has_prefix(name + " type=STREAM"))
    })
  let network = match ts {
    { "state": "running", .. } => "running"
    { "state": "disabled", .. } => "disabled"
    { "state": "needs_login" | "needs_machine_approval", .. } =>
      "login_required"
    _ => "unavailable"
  }
  let node = match ts {
    { "dns_name": String(dns), .. } if network == "running" && dns != "" =>
      digest(@utf8.encode(dns))
    _ => ""
  }
  let ready = network == "running" &&
    node != "" &&
    ts is { "https": { "state": "available", .. }, .. }
  let server = {
    ..empty,
    endpoint_hash: digest(@utf8.encode(endpoint)),
    instance: safe_rex_field(instance),
    host: safe_rex_field(host),
    version: safe_rex_field(version),
    network,
    node,
    pairing: if ready {
      "ready"
    } else {
      "unavailable"
    },
    socket: if bound {
      "verified"
    } else {
      "mismatch"
    },
  }
  try {
    let sessions = @core.rex_ids(self.rex_json(["ls"]), count.to_int())
    guard self.rex_json(["client", "ls"]) is { "clients": Array(clients), .. } else {
      return server
    }
    let cli = clients.any(c => c is { "info": { "kind": "cli", .. }, .. })
    let connections = clients.length() - (if cli { 1 } else { 0 })
    let programs = @core.rex_programs(
      rex_read("ps", ["-ax", "-o", "pid=,ppid=,comm="]),
      pid,
    )
    guard self.rex_json(["server", "status"])
      is { "instance_id": String(same), "session_count": Number(n, ..), .. } &&
      same == instance &&
      n == count else {
      return server
    }
    { ..server, sessions, connections, programs, }
  } catch {
    _ => server
  }
}

///|
async fn Manager::rex_logs(self : Manager, v : @core.RexView) -> Json {
  let result = if !self.mac {
    inspect_local("journalctl", [
      "--user",
      "-u",
      REX_LABEL,
      "-n",
      "40",
      "--no-pager",
    ])
  } else {
    let path = if v.manager == REX_LABEL {
      self.home + "/.local/share/dockhand/rex.log"
    } else {
      self.rex_dir(v) + ".log"
    }
    if @fs.exists(path) && @fs.kind(path, follow_symlink=false) == Regular {
      inspect_local("tail", ["-n", "40", path])
    } else {
      inspect_local(self.rex_cli, [
        "--autostart=false", "server", "logs", "-n", "40",
      ])
    }
  }
  guard result is Ok(text) else { return Json::null() }
  let levels = text
    .to_lower()
    .split("\n")
    .filter_map(line => {
      if line.contains("error") {
        Some("error")
      } else if line.contains("warn") {
        Some("warning")
      } else {
        None
      }
    })
    .collect()
  ToJson::to_json(levels)
}
