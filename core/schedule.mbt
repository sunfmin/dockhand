///|
/// A successful sample resets only its own streak. The third failure
/// saturates so a failed manual verification remains paused.
pub fn streak(
  previous : Int32,
  healthy : Bool,
) -> Int32 where {
  proof_ensure: result => {
    0 <= result &&
    result <= 3 &&
    (!healthy || result == 0) &&
    (healthy || previous < 2 || result == 3)
  },
} {
  if healthy {
    0
  } else if previous >= 2 {
    3
  } else if previous == 1 {
    2
  } else {
    1
  }
}

///|
pub let service_verbs : ReadOnlyArray[(String, String)] = [
  ("status", "Read desired and observed state and check deadlines."),
  ("install", "Pin this build and start the scheduler on first installation."),
  ("start", "Start the installed build and enable automatic startup."),
  ("stop", "Remove automatic startup and stop the scheduler."),
  ("upgrade", "Replace the pinned build when idle with rollback available."),
  ("uninstall", "Remove the unit and installed build. Keep SQLite history."),
  ("recover", "Authorize one fresh check for an open incident."),
  ("check", "Read one local dependency without affecting its schedule."),
  ("run", "Internal local scheduler. Runs until stopped."),
]

///|
pub fn service_verb(verb : String) -> Bool {
  service_verbs.iter().any(entry => entry.0 == verb)
}

///|
fn incident_id(id : String) -> Bool {
  id.length() > 0 && id.length() <= 18 && id.iter().all(c => c is ('0'..<='9'))
}

///|
fn valid_service(verb : String, id : String?, review : Bool) -> Bool {
  match verb {
    "check" => !review && id is Some("tailscale" | "rex")
    "status" | "run" => !review && id is None
    "recover" => id is Some(i) && incident_id(i)
    _ => service_verb(verb) && id is None
  }
}

///|
/// Install converges on an installed service, preserving an explicit stop.
pub fn target(verb : String, before : String) -> String? {
  match (verb, before) {
    ("install", "absent") | ("start", "stopped") => Some("running")
    ("uninstall", _) => Some("absent")
    (_, "absent") => None
    ("stop", _) => Some("stopped")
    _ => Some(before)
  }
}

///|
pub fn recovery(
  verb : String,
  before : String,
  target : String,
) -> Result[String, String] {
  match verb {
    "upgrade" => Err("A successful upgrade retires the previous service build.")
    "uninstall" =>
      Err("The installed service build is removed. History remains.")
    _ if before == target =>
      Err("Repair cannot recreate a failed manager state.")
    _ => {
      let undo = match before {
        "absent" => "uninstall"
        "running" => "start"
        _ => "stop"
      }
      Ok("\{binary} service \{undo}")
    }
  }
}
