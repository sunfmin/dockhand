///|
const SCREEN_AGENT = "com.apple.screensharing.agent"

///|
/// Unknown service names give the same exit and text as a missing grant.
pub const APP_SERVICES = "ScreenCapture, PostEvent, Accessibility, SystemPolicyAllFiles, ListenEvent, AppleEvents, Camera, Microphone, SystemPolicyDesktopFolder, SystemPolicyDocumentsFolder, SystemPolicyDownloadsFolder"

///|
/// Only a recognized reset-only usage permits the old database check.
/// The usage from --info is on stderr with EX_USAGE on macOS 27.
async fn permission_source() -> Result[String, String] {
  match run_local("tccutil", ["--info"], timeout_ms=PROBE_MS) {
    Ok((Some(0 | 64), out, err)) => {
      let help = (@utf8.decode_lossy(out) + @utf8.decode_lossy(err)).trim()
      if help.contains("list -s SERVICE -b BUNDLE_ID") {
        Ok("tccutil")
      } else if help.to_lower()
        is ("usage: tccutil reset service [bundle_id]"
        | "tccutil: usage: tccutil reset service [bundle_id]") {
        Ok("sqlite")
      } else {
        Err("invalid")
      }
    }
    Ok((None, _, _)) => Err("timeout")
    _ => Err("unavailable")
  }
}

///|
/// An absent record has the same answer as a denial. Never retry a failed
/// list against a database that may describe a different scope.
async fn permission(
  source : Result[String, String],
  service : String,
  bundle : String,
) -> Result[String, String] {
  match source {
    Err(reason) => Err(reason)
    Ok("sqlite") => {
      guard bundle == SCREEN_AGENT && service is ("ScreenCapture" | "PostEvent") else {
        return Err("unsupported")
      }
      match
        tcc_count(
          "service='kTCCService\{service}' AND client='\{SCREEN_AGENT}' AND client_type=0",
        ) {
        Ok(text) =>
          match text.trim() {
            "1" => Ok("granted")
            "0" => Ok("not_granted")
            _ => Err("invalid")
          }
        Err(reason) => Err(reason)
      }
    }
    Ok(_) =>
      match
        run_local(
          "tccutil",
          ["list", "-s", service, "-b", bundle],
          timeout_ms=PROBE_MS,
        ) {
        Ok((Some(code), out, err)) if err.is_empty() =>
          match (code, @utf8.decode_lossy(out).trim()) {
            (0, "granted") => Ok("granted")
            (1, "denied") => Ok("not_granted")
            (2, "limited") => Ok("limited")
            _ => Err("invalid")
          }
        Ok((None, _, _)) => Err("timeout")
        _ => Err("unavailable")
      }
  }
}

///|
async fn screen_grants() -> Array[(String, Result[String, String], String)] {
  let source = permission_source()
  let grants = []
  for
    (key, service, fix) in [
      (
        "recording", "ScreenCapture", "Review Screen Recording for Screen Sharing in Privacy & Security.",
      ),
      (
        "control", "PostEvent", "Review input control for Screen Sharing in Sharing.",
      ),
    ] {
    grants.push(
      (
        key,
        permission(source, service, SCREEN_AGENT),
        fix +
        " Recheck with dockhand mac permission \{service} \{SCREEN_AGENT}.",
      ),
    )
  }
  grants
}

///|
/// Kept outside Request so the HTTP server cannot inspect arbitrary apps.
pub async fn mac_permission(args : Array[String]) -> @core.Answer {
  guard args is [service, target] else {
    return @core.Answer::usage("See dockhand mac permission --help.")
  }
  app_permission(service, target, handoff=false)
}

///|
fn valid_bundle(bundle : String) -> Bool {
  bundle.length() <= 255 &&
  bundle.contains(".") &&
  bundle
  .split(".")
  .all(part => {
    part != "" &&
    !part.has_prefix("-") &&
    part.iter().all(c => c is ('A'..<='Z' | 'a'..<='z' | '0'..<='9' | '-'))
  })
}

///|
async fn app_permission(
  service : String,
  target : String,
  handoff~ : Bool,
) -> @core.Answer {
  let page = match service {
    "ScreenCapture" => "screen-recording"
    "Accessibility" => "accessibility"
    "SystemPolicyAllFiles" => "full-disk-access"
    "AppleEvents" => "automation"
    "RemoteDesktop" => "remote-desktop"
    "PostEvent" if target == SCREEN_AGENT => "sharing"
    _ => ""
  }
  let path = target.has_prefix("/")
  guard (!handoff || page != "") &&
    (
      service == "RemoteDesktop" ||
      APP_SERVICES.split(", ").any(name => name == service)
    ) &&
    (if path {
      target.length() <= 1024 &&
      target.iter().all(c => c >= ' ' && c != '\u007f') &&
      target[1:].split("/").all(part => !(part is ("" | "." | "..")))
    } else {
      valid_bundle(target)
    }) else {
    return @core.Answer::usage(
      "Choose a service and bundle ID or exact executable path. See dockhand mac --help.",
    )
  }
  let source = match inspect_local("uname", ["-s"]) {
    Ok(os) if os.trim() != "Darwin" => Err("unsupported")
    Ok(_) if path => Ok("path")
    Ok(_) if service == "RemoteDesktop" => Err("unsupported")
    Ok(_) => permission_source()
    Err(reason) => Err(reason)
  }
  let result = if source is Ok("path") {
    path_permission(service, target)
  } else {
    permission(source, service, target)
  }
  let arg = if path {
    "'" + target.replace(old="'", new="'\\''") + "'"
  } else {
    target
  }
  let fields : Map[String, Json] = {
    "mac": Json::string(if handoff { "settings" } else { "permission" }),
    "service": Json::string(service),
    "source": Json::string(source.unwrap_or("unknown")),
    "status": Json::string(result.unwrap_or("unavailable")),
    "resume": Json::string("dockhand mac permission \{service} \{arg}"),
  }
  fields[if path { "path" } else { "bundle" }] = Json::string(target)
  if result is Err(reason) {
    fields["reason"] = Json::string(reason)
  }
  if handoff || path {
    fields["effective"] = "unknown"
    let steps : Array[Json] = []
    if result is Ok("granted") {
      steps.push("Already granted in this record. No Settings change needed.")
    } else if result is Err("unverified_path") {
      steps.push(
        "Verify your login, canonical path, ownership and execute permission. Retry with the exact file, without links.",
      )
    } else if handoff {
      fields["open"] = Json::string("dockhand mac settings open \{page}")
      steps.push(
        "Use Standard Screen Sharing as yourself on the verified Mac. Unlock and check the named page and target. Opening it proves no grant.",
      )
      if path {
        steps.push(
          "Verify this exact executable and its build. Where available use Add and Go to Folder to select that file. Never substitute a bundle, SSH, Rex, shell or terminal.",
        )
      } else {
        steps.push(
          "Verify the application and bundle ID. Check the intended destination for app control.",
        )
      }
      steps.push(
        "If the target is missing and Add is unavailable, check for a request from the app. Handle protected controls, consent, passwords and Touch ID yourself. You may cancel or leave unchanged.",
      )
      steps.push(
        "After your decision, follow any app restart prompt and run resume. An unavailable check needs manual verification.",
      )
    }
    steps.push(
      "Check the same app in its intended launch context. SSH and your GUI login can have different responsible processes.",
    )
    fields["next"] = Json::array(steps)
  }
  report(Json::object(fields))
}
