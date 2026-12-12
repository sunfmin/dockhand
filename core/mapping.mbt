///|
pub let mapping_verbs : ReadOnlyArray[(String, String)] = [
  ("inspect", "Read the live UDP binding and latest maintenance result."),
  (
    "import", "Stage the sole mapping observed under a previous job, without renewing.",
  ),
  ("handoff", "Authorize the scheduler to maintain this binding."),
  ("release", "Stop renewal and let outstanding leases expire."),
]

///|
/// A 4:8:4 MAP-E port set excludes the low block.
fn allowed_port(
  port : Int32,
  psid : Int32,
) -> Bool where {
  proof_ensure: result => {
    result ==
    (
      port >= 1024 &&
      port <= 65535 &&
      (psid == -1 || (port >= 4096 && port / 16 % 256 == psid))
    )
  },
} {
  port_allowed(port, true) &&
  (psid == -1 || (port >= 4096 && port / 16 % 256 == psid))
}

///|
/// Zero follows the listener. A supplied PSID selects the top allowed
/// port when no fixed port was requested.
pub fn mapping_port(port : String?, psid : String?) -> Int32 raise {
  let set = match psid {
    None => -1
    Some(s) => decimal(s)
  }
  guard (psid is None || set >= 0) && set <= 255 else { fail("invalid psid") }
  let n = match port {
    None | Some("auto") => if set < 0 { return 0 } else { 61455 + set * 16 }
    Some(s) => decimal(s)
  }
  guard allowed_port(n, set) else { fail("invalid port") }
  n
}

///|
/// Both endpoints must survive review. Even a matching old entry
/// remains somebody else's until it expires.
fn transferable(
  absent : Bool,
  vacant : Bool,
  same : Bool,
  ready : Bool,
) -> Bool where {
  proof_ensure: result => result == (absent && vacant && same && ready),
} {
  absent && vacant && same && ready
}

///|
/// Project an observation into stable review evidence. Do not store
/// gateway addresses, process IDs or a decreasing lease lifetime.
pub fn import_binding(live : Json) -> Json? {
  guard live
    is {
      "legacy": True,
      "result": "observing",
      "gateway_hash": String(hash),
      "internal": inside,
      "mappings": [
        { "external": Number(p, ..), "lease": Number(seconds, ..), .. },
      ],
      ..
    } &&
    port_allowed(p.to_int(), true) &&
    seconds > 0 else {
    return None
  }
  Some({
    "gateway_hash": Json::string(hash),
    "internal": inside,
    "external": ToJson::to_json(p.to_int()),
  })
}

///|
pub fn import_port(binding : Json) -> Int32 {
  match binding {
    { "external": Number(p, ..), .. } => p.to_int()
    _ => -1
  }
}

///|
pub fn can_handoff(binding : Json, live : Json, ready : Bool) -> Bool {
  guard live
    is {
      "gateway_hash": String(hash),
      "internal": inside,
      "target": target,
      ..
    } else {
    return false
  }
  transferable(
    live is { "legacy": False, .. },
    live is { "result": "missing", "mappings": [], .. },
    binding ==
    {
      "gateway_hash": Json::string(hash),
      "internal": inside,
      "external": target,
    },
    ready,
  )
}
