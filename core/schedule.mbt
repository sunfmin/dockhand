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
/// A paused row is eligible once more only on an explicit recovery.
pub fn delay_ms(failures : Int32) -> Int64 {
  match failures {
    0 => 60000L
    1 => 120000L
    _ => 240000L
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
pub fn recovery(verb : String, before : String, target : String) -> Json {
  match verb {
    _ if before == target && verb != "upgrade" =>
      {
        "undo": null,
        "irreversible": "Repair cannot recreate a failed manager state.",
      }
    "upgrade" =>
      {
        "undo": null,
        "irreversible": "A successful upgrade retires the previous service build.",
      }
    "uninstall" =>
      {
        "undo": null,
        "irreversible": "The installed service build is removed. History remains.",
      }
    _ => {
      let undo = match before {
        "absent" => "uninstall"
        "running" => "start"
        _ => "stop"
      }
      { "undo": [Json::string("\{binary} service \{undo}")] }
    }
  }
}
