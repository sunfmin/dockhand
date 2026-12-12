///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Route {
  id : String
  public_ip : String
  bind : String
  to : String
  reporter : String
  node : String
  system : String
  access : String
  pin : String
}

///|
pub let relay_verbs : ReadOnlyArray[(String, String)] = [
  ("ls", "List local intent and observed Linux managers."),
  ("inspect", "Inspect one UDP port or derp."),
  ("deploy", "Review a new listener or update its target."),
  ("report", "Report a public endpoint with the designated credential."),
  ("sync", "Reconcile approved UDP entries with current peer evidence."),
  ("uninstall", "Review removal of one managed entry."),
]

///|
fn decimal(text : String) -> Int32 {
  guard text.length() >= 1 &&
    text.length() <= 5 &&
    (text.length() == 1 || !text.has_prefix("0")) else {
    return -1
  }
  let mut n = 0
  for c in text {
    guard c is ('0'..<='9') else { return -1 }
    n = n * 10 + c.to_int() - 48
  }
  n
}

///|
fn port_allowed(
  p : Int32,
  listener : Bool,
) -> Bool where {
  proof_ensure: result => {
    result == (p >= 1 && p <= 65535 && (!listener || p >= 1024))
  },
} {
  p > 0 && p < 65536 && (!listener || p >= 1024)
}

///|
fn address(ip : String, is_bind : Bool) -> Bool {
  let parts = ip.split(".").map(p => decimal(p.to_owned())).collect()
  guard parts is [a, b, c, _] && parts.all(n => n >= 0 && n <= 255) else {
    return false
  }
  if a == 0 || a == 127 || a >= 224 || (a == 169 && b == 254) {
    return false
  }
  is_bind ||
  !(a == 10 ||
  (a == 100 && b >= 64 && b <= 127) ||
  (a == 172 && b >= 16 && b <= 31) ||
  (
    a == 192 &&
    (b == 168 || (b == 0 && (c == 0 || c == 2)) || (b == 88 && c == 99))
  ) ||
  (a == 198 && (b == 18 || b == 19 || (b == 51 && c == 100))) ||
  (a == 203 && b == 0 && c == 113))
}

///|
pub fn endpoint(text : String) -> String? {
  guard text.split(":").collect() is [ip, port] &&
    address(ip.to_owned(), false) &&
    port_allowed(decimal(port.to_owned()), false) else {
    return None
  }
  Some(ip.to_owned())
}

///|
fn Route::valid(r : Route, verb : String, review : Bool) -> Bool {
  let udp = port_allowed(decimal(r.id), true)
  let empty = r.reporter == "" && r.node == "" && r.system == ""
  let plain = r.access == "" && r.pin == ""
  if verb == "deploy" {
    guard address(r.public_ip, false) else { return false }
    if r.id == "derp" {
      return empty &&
        (r.bind == "" || address(r.bind, true)) &&
        r.to == "" &&
        r.access is ("verified" | "public") &&
        r.pin.length() == 64 &&
        r.pin.iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
    }
    guard udp && plain && (r.bind == "" || address(r.bind, true)) else {
      return false
    }
    if empty {
      return endpoint(r.to) is Some(ip) && ip != r.public_ip && ip != r.bind
    }
    return r.to == "" &&
      identifier(r.node) &&
      (
        (identifier(r.reporter) && r.system == "") ||
        (
          r.reporter == "" &&
          port_allowed(decimal(r.system), true) &&
          r.id != r.system
        )
      )
  }
  guard plain && empty && r.public_ip == "" && r.bind == "" else {
    return false
  }
  if verb == "report" {
    return udp && endpoint(r.to) is Some(_)
  }
  guard r.to == "" else { return false }
  match verb {
    "ls" => !review && r.id == ""
    "inspect" => !review && (udp || r.id == "derp")
    "sync" => r.id == ""
    "uninstall" => udp || r.id == "derp"
    _ => false
  }
}

///|
pub fn Route::line(r : Route, verb : String) -> String {
  let args = ["dockhand", "relay", verb, r.id]
  for
    (name, value) in [
      ("public", r.public_ip),
      ("bind", r.bind),
      ("to", r.to),
      ("reporter", r.reporter),
      ("node", r.node),
      ("system", r.system),
      ("access", r.access),
      ("pin", r.pin),
    ] {
    if value != "" {
      args.push("--" + name)
      args.push(value)
    }
  }
  args.join(" ")
}

///|
/// Require one unambiguous peer and one matching public endpoint.
/// Names, peer ordering and a common NAT address confer no authority.
pub fn peer_target(view : Json, node : String, ip : String) -> String? {
  guard view is { "SelfNode": { "User": owner, .. }, "Peers": Array(peers), .. } &&
    owner is Number(n, ..) &&
    n > 0 &&
    n <= 9007199254740991.0 &&
    n.floor() == n else {
    return None
  }
  let found = peers.filter(p => {
    p is { "StableID": String(id), .. } && id == node
  })
  guard found
    is [{ "User": user, "Online": True, "Endpoints": Array(endpoints), .. }] &&
    user == owner else {
    return None
  }
  let mut target = None
  for item in endpoints {
    if item is String(s) && endpoint(s) == Some(ip) {
      if target is Some(prev) && s != prev {
        return None
      }
      target = Some(s)
    }
  }
  target
}

///|
pub fn Route::listen(r : Route) -> String {
  if r.bind == "" {
    r.public_ip
  } else {
    r.bind
  }
}

///|
/// Updates keep a listener's identity. A report can change only its own
/// endpoint and the Rex endpoints explicitly linked to that listener.
pub fn routes(
  before : Array[Route],
  verb : String,
  r : Route,
  view : Json,
  live : Array[String],
  locals : Array[String],
) -> Result[Array[Route], String] {
  let next = before.copy()
  let old = before.search_by(x => x.id == r.id)
  match verb {
    "deploy" => {
      if r.reporter != "" && !live.contains(r.reporter) {
        return Err("Use a live viewer credential ID.")
      }
      if old is Some(i) {
        let o = before[i]
        if o.system != r.system ||
          o.node != r.node ||
          o.reporter != r.reporter ||
          (
            o.id != "derp" &&
            (o.public_ip != r.public_ip || o.listen() != r.listen())
          ) {
          return Err("Listener already assigned. Review uninstall first.")
        }
        if r.node == "" {
          next[i] = r
        }
      } else {
        next.push(r)
      }
    }
    "report" => {
      guard old is Some(i) else { return Err("Unknown listener.") }
      let o = before[i]
      guard o.reporter != "" &&
        live.contains(o.reporter) &&
        endpoint(r.to) is Some(ip) &&
        peer_target(view, o.node, ip) == Some(r.to) else {
        return Err("Report needs the registered node's online public endpoint.")
      }
      next[i] = { ..o, to: r.to, }
    }
    "uninstall" => {
      if next.any(x => x.system == r.id) {
        return Err("Remove dependent Rex listeners first.")
      }
      return Ok(next.filter(x => x.id != r.id))
    }
    "sync" =>
      for i, x in next {
        if x.reporter != "" &&
          (
            !live.contains(x.reporter) ||
            (
              endpoint(x.to) is Some(ip) &&
              peer_target(view, x.node, ip) != Some(x.to)
            )
          ) {
          next[i] = { ..x, to: "", }
        }
      }
    _ => return Err("Use deploy, report, sync or uninstall.")
  }
  for i, x in next {
    if x.system != "" && (verb == "sync" || x.id == r.id || x.system == r.id) {
      guard next.iter().find_first(y => y.id == x.system && y.system == "")
        is Some(parent) &&
        parent.public_ip == x.public_ip &&
        parent.listen() == x.listen() &&
        parent.node != x.node else {
        return Err("Use a separate system listener on this relay address.")
      }
      let target = match endpoint(parent.to) {
        Some(ip) => peer_target(view, x.node, ip).unwrap_or("")
        None => ""
      }
      next[i] = {
        ..x,
        to: if target == parent.to ||
          next.any(y => y.id != x.id && y.to == target) {
          ""
        } else {
          target
        },
      }
    }
  }
  for x in next {
    if x.id == "3478" && next.any(y => y.id == "derp") {
      return Err("STUN needs UDP 3478.")
    }
    if x.to != "" {
      guard endpoint(x.to) is Some(ip) &&
        !locals.contains(ip) &&
        !next.any(y => {
          y.public_ip == ip ||
          y.listen() == ip ||
          (x.to == y.to && x.id != y.id)
        }) else {
        return Err("Local, duplicate or looping destination.")
      }
    }
  }
  Ok(next)
}

///|
/// One table per listener. Both NAT directions name the original local
/// socket. Only traffic translated to this endpoint gets masqueraded.
pub fn Route::rules(r : Route) -> String {
  guard r.to.split(":").collect() is [ip, port] else { return "" }
  let bind = r.listen()
  (
    $|table ip dockhand_\{r.id} {
    $|chain pre {
    $|type nat hook prerouting priority -101; policy accept;
    $|ip daddr \{bind} fib daddr type local udp dport \{r.id} dnat to \{r.to}
    $|}
    $|chain post {
    $|type nat hook postrouting priority 100; policy accept;
    $|ct status dnat ct original ip daddr \{bind} ct original proto-dst \{r.id} ip daddr \{ip} udp dport \{port} masquerade
    $|}
    $|}
    $|
  )
}

///|
/// Inspect the distributed map without changing it. A matching certificate
/// alone cannot establish that clients still have their default fallback.
pub fn derp_map(r : Route, map : Json) -> String {
  guard map is { "Regions": Object(regions), .. } else { return "unknown" }
  if map is { "OmitDefaultRegions": True, .. } {
    return "defaults_omitted"
  }
  let mut count = 0
  for _, region in regions {
    guard region is { "Nodes": Array(nodes), .. } else { continue }
    for node in nodes {
      if node
        is {
          "HostName": String(host),
          "CertName": String(pin),
          "DERPPort": 8443,
          "STUNPort": 3478,
          ..
        } &&
        host == r.public_ip &&
        pin == "sha256-raw:" + r.pin {
        if node is { "IPv4": String(ip), .. } && ip != host {
          return "mismatch"
        }
        count += 1
      }
    }
  }
  if count == 1 {
    "matched"
  } else {
    "mismatch"
  }
}
