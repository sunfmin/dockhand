///|
pub let mapping_verbs : ReadOnlyArray[(String, String)] = [
  ("inspect", "Read the live UDP binding and latest maintenance result."),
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
  if port > 65535 {
    false
  } else if psid == -1 {
    port >= 1024
  } else {
    port >= 4096 && port / 16 % 256 == psid
  }
}

///|
fn decimal(s : String) -> Int32 raise {
  let n = @string.parse_int(s)
  guard n >= 0 && n.to_string() == s else { fail("invalid decimal") }
  n
}

///|
/// Zero follows the listener. A supplied PSID selects the top allowed
/// port when no fixed port was requested.
pub fn mapping_port(port : String?, psid : String?) -> Int32 raise {
  let set = match psid {
    None => -1
    Some(s) => decimal(s)
  }
  guard set <= 255 else { fail("invalid psid") }
  let n = match port {
    None | Some("auto") => if set < 0 { return 0 } else { 61455 + set * 16 }
    Some(s) => decimal(s)
  }
  guard allowed_port(n, set) else { fail("invalid port") }
  n
}
