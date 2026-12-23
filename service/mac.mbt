///|
/// Bound one pass of the setup script, to end only a hang: a kill can cut a
/// repair short. It runs dozens of programs in turn, a third of a second in
/// all, and more than 11 s where other work starved them of the CPU.
pub const SETUP_MS : Int32 = 60000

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
/// The end of the last line of `first`, or with nothing there of `second`, in
/// a bound fit for one message.
fn last_words(first : Bytes, second : Bytes) -> String {
  fn last(bytes : Bytes) -> String {
    let text = @utf8.decode_lossy(bytes).trim().to_owned()
    let line = text.split("\n").last().unwrap_or("")
    let chars = line.iter().map(c => if c < ' ' { ' ' } else { c }).to_array()
    let from = if chars.length() > 200 { chars.length() - 200 } else { 0 }
    String::from_array(chars[from:])
  }
  match (last(first), last(second)) {
    ("", "") => "none"
    ("", said) | (said, _) => said
  }
}

///|
/// One pass of the setup script: its answer, or the refusal that says how the
/// pass ended without one.
async fn setup_pass(
  name : String,
  repairs : Array[String],
  script~ : String = mac_script(name),
  timeout_ms~ : Int32 = SETUP_MS,
) -> Result[Map[String, Json], @core.Answer] {
  let (args, pass) = if repairs.is_empty() {
    (["--dry-run"], "checking")
  } else {
    (["--apply", ..repairs], "repairing \{repairs.join(", ")}")
  }
  let by_hand = "run the script of dockhand mac bootstrap \{name} with /bin/bash and --dry-run"
  let (ended, fix) = match
    run_local(
      "/bin/bash",
      ["-p", "-c", script, "dockhand", ..args],
      timeout_ms~,
    ) {
    Ok((Some(0), stdout, stderr)) => {
      let answer = @json.parse(@utf8.decode(stdout)) catch { _ => Json::null() }
      if answer is Object(fields) && fields.get("steps") is Some(Array(_)) {
        fields["mac"] = "apply"
        return Ok(fields)
      }
      (
        "answered what could not be read. Last words: \{last_words(stdout, stderr)}",
        "To see its whole answer, \{by_hand}. Look for a program on PATH that is not the system's.",
      )
    }
    Ok((Some(code), stdout, stderr)) => {
      let how = if code < 0 {
        "was ended by signal \{-code}"
      } else {
        "exited with code \{code}"
      }
      (
        "\{how}. Last words: \{last_words(stderr, stdout)}",
        "Mend what its last words name. To see all it says, \{by_hand}.",
      )
    }
    Ok((None, stdout, stderr)) =>
      (
        "ran past its limit of \{timeout_ms} ms and was stopped. Last words: \{last_words(stdout, stderr)}",
        "The step after the last one named was still running. Check this Mac's load and that step's program.",
      )
    Err(reason) =>
      (
        "could not run /bin/bash: \{reason}",
        "Check that this account may run /bin/bash and start more processes.",
      )
  }
  Err(
    @core.Answer::refuse(
      JobFailed,
      "Mac setup, \{pass}, \{ended}",
      "\{fix} Then run dockhand mac check \{name} and review any repair again. Completed steps stay in place.",
    ),
  )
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
  let fields = match setup_pass(name, []) {
    Ok(fields) => fields
    Err(refusal) => return refusal
  }
  guard! fields.get("steps") is Some(Array(steps))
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
  let after = match setup_pass(name, repairs) {
    Ok(after) => after
    Err(refusal) => return refusal
  }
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
    mdm_status() == "enrolled",
    "Finish Hexnode MDM enrollment and approve management in System Settings.",
  )
  check(
    "full_disk",
    full_disk(),
    "Run dockhand mac profile on this Mac, replace the profile in Hexnode and recheck with permission to read TCC.",
  )
  for (key, grant) in screen_grants() {
    let fix = if key == "recording" {
      "Grant Screen Recording to Screen Sharing."
    } else {
      "Allow Screen Sharing to control input in Sharing."
    }
    check(
      key,
      grant is Ok("granted"),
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

///|
async fn mdm_status() -> String {
  guard inspect_local("profiles", ["status", "-type", "enrollment"])
    is Ok(status) else {
    return "unknown"
  }
  for line in status.split("\n") {
    if line == "MDM enrollment: Yes" || line.has_prefix("MDM enrollment: Yes (") {
      return "enrolled"
    }
    if line == "MDM enrollment: No" {
      return "not_enrolled"
    }
  }
  "unknown"
}
