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
  guard args is [service, bundle] &&
    APP_SERVICES.split(", ").any(name => name == service) &&
    bundle.length() <= 255 &&
    bundle.contains(".") &&
    bundle
    .split(".")
    .all(part => {
      part != "" &&
      !part.has_prefix("-") &&
      part.iter().all(c => c is ('A'..<='Z' | 'a'..<='z' | '0'..<='9' | '-'))
    }) else {
    return @core.Answer::usage(
      "Run dockhand mac permission ScreenCapture com.apple.screensharing.agent or see dockhand mac --help.",
    )
  }
  let source = match inspect_local("uname", ["-s"]) {
    Ok(os) if os.trim() == "Darwin" => permission_source()
    Ok(_) => Err("unsupported")
    Err(reason) => Err(reason)
  }
  let result = permission(source, service, bundle)
  let fields : Map[String, Json] = {
    "mac": "permission",
    "bundle": Json::string(bundle),
    "service": Json::string(service),
    "source": Json::string(source.unwrap_or("unknown")),
    "status": Json::string(result.unwrap_or("unavailable")),
    "resume": Json::string("dockhand mac permission \{service} \{bundle}"),
  }
  if result is Err(reason) {
    fields["reason"] = Json::string(reason)
  }
  report(Json::object(fields))
}
