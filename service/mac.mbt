///|
/// Bound one pass of the setup script. It runs dozens of programs in turn, so
/// a busy host takes it past READ_MS, and a kill there can cut a repair short.
pub const SETUP_MS : Int32 = 20000

///|
/// The script is also the installed system probe. No login environment,
/// stdin, diagnostic output or credentials cross the child boundary.
async fn mac_probe(
  script : String,
  args : Array[String],
  timeout_ms~ : Int32 = READ_MS,
) -> String? {
  match
    inspect_local(
      "/bin/bash",
      ["-p", "-c", script, "dockhand", ..args],
      timeout_ms~,
    ) {
    Ok(text) => Some(text.trim().to_owned())
    Err(_) => None
  }
}

///|
fn mac_error() -> @core.Answer {
  @core.Answer::refuse(
    JobFailed,
    "Mac setup did not return a complete observation.",
    "Run dockhand mac check NAME on macOS. Check PATH and retry any incomplete steps.",
  )
}

///|
async fn system_steps(
  name : String,
  repairs : Array[String],
) -> Map[String, Json]? {
  let args = if repairs.is_empty() {
    ["--dry-run"]
  } else {
    ["--apply", ..repairs]
  }
  guard mac_probe(mac_script(name), args, timeout_ms=SETUP_MS) is Some(text) &&
    (@json.parse(text) catch { _ => Json::null() }) is Object(fields) &&
    fields.get("steps") is Some(Array(_)) else {
    return None
  }
  fields["mac"] = "apply"
  Some(fields)
}

///|
async fn mac(
  verb : String,
  name : String,
  confirm : String?,
  dry_run : Bool,
  caller : @core.Caller,
  db : String,
) -> @core.Answer {
  if verb == "bootstrap" {
    return report({
      "mac": "bootstrap",
      "script": Json::string(mac_script(name)),
    })
  }
  if verb == "profile" {
    guard daemon_signature() is Some((path, requirement)) else {
      return @core.Answer::refuse(
        JobFailed,
        "Cannot verify the running system tailscaled.",
        "Check launchctl print system/com.tailscale.tailscaled and codesign -dr - on its program. Retry dockhand mac profile.",
      )
    }
    return report({
      "mac": "profile",
      "mobileconfig": Json::string(profile(path, requirement)),
    })
  }
  guard system_steps(name, []) is Some(fields) &&
    fields.get("steps") is Some(Array(steps)) else {
    return mac_error()
  }
  if verb == "check" {
    return mac_check(name, steps)
  }
  let effect = Json::object(fields)
  if dry_run {
    return report(effect)
  }
  let repairs = steps.filter_map(row => {
    match row {
      { "step": String(key), "repair": True, .. } => Some(key)
      _ => None
    }
  })
  let store = open_store(db)
  defer store.close()
  let request = @core.Request::Mac(
    verb~,
    name=Some(name),
    confirm=None,
    dry_run=false,
  )
  let answer = reviewed(
    store,
    caller,
    request,
    confirm,
    "dockhand mac apply \{name}",
    _ => effect.stringify(),
    tx => {
      record(tx, caller, request, {
        "object": Json::string(name),
        "repairs": ToJson::to_json(repairs),
        "verification": "authorized",
      })
      report(effect)
    },
    dry_run=false,
    direct=repairs.is_empty(),
  )
  if repairs.is_empty() || !(answer is Report(..)) {
    return answer
  }
  guard system_steps(name, repairs) is Some(after) else { return mac_error() }
  let result = Json::object(after)
  store.write(dry_run=false, tx => {
    record(tx, caller, request, result)
    tx.change(kind="mac", id=name, from=Some(effect), to=Some(result))
  })
  |> ignore
  report(result)
}

///|
async fn mac_check(name : String, observed : Array[Json]) -> @core.Answer {
  let steps = observed.filter(row => {
    if row is Object(fields) {
      fields.remove("repair")
    }
    !(row is { "step": "admin", .. })
  })
  fn check(key : String, ready : Bool, fix : String) {
    steps.push(
      if ready {
        { "step": Json::string(key), "status": "ready" }
      } else {
        {
          "step": Json::string(key),
          "status": "pending",
          "fix": Json::string(fix),
        }
      },
    )
  }
  check(
    "admin",
    observed.any(row => row is { "step": "admin", "status": "ready", .. }) ||
    (
      inspect_local("id", ["-Gn"]) is Ok(groups) &&
      groups.trim().split(" ").any(group => group == "admin")
    ),
    "Use an authorized administrator account for acceptance and a root console for repairs.",
  )
  let self = if steps.any(row => {
      row is { "step": "boot", "status": "ready", .. }
    }) &&
    tailscale_status() is Ok(stdout) {
    @discovery.status(
      source="system",
      at_ms=0L,
      exit_code=0,
      stdout~,
      stderr="",
    ).sightings
    .iter()
    .find_first(row => row.is_self)
  } else {
    None
  }
  check(
    "system",
    self is Some({ presence: Online, name: Some(label), .. }) && label == name,
    "Check dockhand ls. Verify self is online and use tailscale set --hostname=\{name} at the console.",
  )
  check(
    "mdm",
    inspect_local("profiles", ["status", "-type", "enrollment"]) is Ok(status) &&
    status
    .split("\n")
    .any(line => {
      line == "MDM enrollment: Yes" || line.has_prefix("MDM enrollment: Yes (")
    }),
    "Finish Hexnode MDM enrollment and approve management in System Settings.",
  )
  check(
    "full_disk",
    full_disk(),
    "Run dockhand mac profile on this Mac, replace the profile in Hexnode and recheck with permission to read TCC.",
  )
  for
    (key, service, fix) in [
      (
        "recording", "ScreenCapture", "Grant Screen Recording to Screen Sharing.",
      ),
      (
        "control", "PostEvent", "Allow Screen Sharing to control input in Sharing.",
      ),
    ] {
    check(
      key,
      tcc(
        "service='kTCCService\{service}' AND client='com.apple.screensharing.agent' AND client_type=0",
      ),
      fix + " Recheck with permission to read TCC.",
    )
  }
  check(
    "agent",
    (launchd_agent() catch { _ => "unknown" }) == "running",
    "Log in as the agent user and check dockhand service status. Review service install or start.",
  )
  check(
    "rex",
    health("rex") == "running",
    "Check the local Rex agent with dockhand service check rex.",
  )
  report({
    "mac": "check",
    "resume": Json::string("dockhand mac check \{name}"),
    "name": Json::string(name),
    "host": @core.optional_json(self.map(host_id)),
    "ready": Json::boolean(steps.all(row => row is { "status": "ready", .. })),
    "steps": Json::array(steps),
  })
}
