///|
/// Collector output and parse errors can contain private host data.
/// Keep just the bounded reason and the local check that can resolve it.
fn probe_gap(
  result : Result[String, String],
  fix : String,
  invalid~ : String = "invalid",
) -> Json {
  gap(
    match result {
      Err(reason) => reason
      Ok(_) => invalid
    },
    fix,
  )
}

///|
fn reading(
  result : Result[String, String],
  fix : String,
  parse : (String) -> Json raise,
) -> Json {
  if result is Ok(text) {
    try {
      return parse(text)
    } catch {
      _ => ()
    }
  }
  probe_gap(result, fix)
}

///|
async fn resources(
  fields : Map[String, Json],
  os : StringView,
  owner : Bool,
) -> Unit {
  let mac = os == "Darwin"
  let mut usage = None
  if mac {
    let result = inspect_local(
      "hostvitals",
      ["now", "--seconds", "1", "--top", "1"],
      timeout_ms=7000,
    )
    let sample = @json.parse(result.unwrap_or("")) catch { _ => Json::null() }
    if sample is { "host": host, .. } {
      for key, value in @core.mac_vitals(host) {
        fields[key] = value
      }
    }
    if sample is { "processes": Array(rows), .. } {
      usage = Some(@core.process_usage(Json::array(rows), owner)) catch {
        _ => None
      }
    }
    if !fields.contains("cpu") ||
      !fields.contains("memory") ||
      !fields.contains("pressure") ||
      usage is None {
      fields["hostvitals"] = probe_gap(
        result,
        "Check hostvitals doctor and hostvitals now.",
        invalid="incomplete",
      )
    }
  }
  let probes = if mac {
    [
      ("memory", "sysctl", ["-n", "hw.memsize"]),
      ("cpu", "sysctl", ["-n", "vm.loadavg"]),
      ("pressure", "sysctl", ["-n", "kern.memorystatus_vm_pressure_level"]),
    ]
  } else {
    [
      ("memory", "cat", ["/proc/meminfo"]),
      ("cpu", "cat", ["/proc/loadavg"]),
      ("pressure", "cat", ["/proc/pressure/memory"]),
    ]
  }
  probes.push(("disk", "df", ["-Pk", "/"]))
  for (key, prog, args) in probes {
    if fields.contains(key) {
      continue
    }
    let fix = "Check " + prog + " " + args.join(" ") + "."
    fields[key] = reading(inspect_local(prog, args), fix, text => {
      @core.resource(key, text, mac)
    })
  }
  if mac && fields["memory"] is Object(mem) && !mem.contains("free_percent") {
    let fix = "Check sysctl -n kern.memorystatus_level."
    mem["free_percent"] = reading(
      inspect_local("sysctl", ["-n", "kern.memorystatus_level"]),
      fix,
      raw => {
        let n = @string.parse_int(raw.trim())
        guard n >= 0 && n <= 100 else { fail("percent") }
        ToJson::to_json(n)
      },
    )
  }
  if os == "Linux" && fields["cpu"] is Object(cpu) {
    let fix = "Check cat /proc/stat for increasing CPU counters."
    let before = inspect_local("cat", ["/proc/stat"])
    if before is Ok(_) {
      @async.sleep(250)
    }
    cpu["busy_percent"] = match (before, inspect_local("cat", ["/proc/stat"])) {
      (Ok(a), Ok(b)) =>
        Json::number(@core.linux_busy(a, b)) catch {
          _ => gap("invalid", fix)
        }
      (Err(reason), _) | (_, Err(reason)) => gap(reason, fix)
    }
  }
  let (users, agents) = match usage {
    Some(pair) => pair
    None => {
      let result = inspect_local("ps", ["-ax", "-o", "uid=,pcpu=,rss=,comm="])
      @core.process_usage(Json::string(result.unwrap_or("")), owner) catch {
        _ => {
          let missing = probe_gap(
            result, "Check ps -ax -o uid=,pcpu=,rss=,comm=.",
          )
          (missing, missing)
        }
      }
    }
  }
  fields["process_source"] = if usage is Some(_) { "hostvitals" } else { "ps" }
  fields["users"] = users
  fields["agents"] = agents
}

///|
async fn permissions(mac : Bool) -> Json {
  let fields : Map[String, Json] = { "root": Json::boolean(uid() == 0) }
  if mac {
    for
      (key, service) in [
        ("recording", "ScreenCapture"),
        ("control", "PostEvent"),
      ] {
      let result = tcc_count(
        "service='kTCCService\{service}' AND client='com.apple.screensharing.agent' AND client_type=0",
      )
      let fix = "Check access to TCC with dockhand mac check."
      fields[key] = reading(result, fix, text => {
        guard text.trim() is ("0" | "1") else { fail("permission") }
        Json::boolean(text.trim() == "1")
      })
    }
    fields["full_disk"] = if full_disk() {
      Json::boolean(true)
    } else {
      gap(
        "unverified", "Check the daemon signature and TCC access with dockhand mac check.",
      )
    }
  }
  Json::object(fields)
}

///|
async fn rex_summary(initial : Result[String, String]) -> Json {
  let fix = "Check the default server with dockhand rex inspect."
  if initial is Err(reason) {
    return gap(reason, fix)
  }
  let v = manager(".", label=REX_LABEL).observe_rex(initial~) catch {
    _ => return gap("unavailable", fix)
  }
  if v.socket == "unknown" {
    return gap("incomplete", fix)
  }
  let fields : Map[String, Json] = {
    "socket": Json::string(v.socket),
    "verified": Json::boolean(v.verified()),
    "network": Json::string(v.network),
    "pairing": Json::string(v.pairing),
    "version": version_number(v.version, fix),
  }
  if v.connections < 0 {
    fields["work"] = gap("incomplete", fix)
  } else {
    fields["busy"] = Json::boolean(v.busy())
    fields["sessions"] = ToJson::to_json(v.sessions.length())
    fields["connections"] = ToJson::to_json(v.connections)
    fields["programs"] = ToJson::to_json(v.programs.length())
  }
  Json::object(fields)
}

///|
/// Ignore build details, diagnostics, and arbitrary suffixes.
fn version_number(value : String, fix : String) -> Json {
  let prefix = value
    .trim()
    .split("\n")
    .next()
    .unwrap_or("")
    .split("-")
    .next()
    .unwrap_or("")
  if prefix.contains(".") && @core.numeric_version(prefix) {
    Json::string(prefix.to_owned())
  } else {
    gap("invalid", fix)
  }
}

///|
async fn versions(version : String, mac : Bool) -> Json {
  let fields : Map[String, Json] = { "dockhand": Json::string(version) }
  let os = if mac {
    ("os", "sw_vers", ["-productVersion"])
  } else {
    ("os", "uname", ["-r"])
  }
  for (key, program, args) in [os, ("tailscale", "tailscale", ["version"])] {
    let fix = "Check " + program + " " + args.join(" ") + "."
    fields[key] = reading(inspect_local(program, args), fix, text => {
      version_number(text, fix)
    })
  }
  let fix = "Check rex version --json."
  fields["rex"] = version_number(rex_version("rex"), fix) catch {
    _ => gap("unavailable", fix)
  }
  Json::object(fields)
}
