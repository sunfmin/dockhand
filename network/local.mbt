///|
/// Only this projection can cross the observation boundary. An absent list
/// means inspection failed. An empty list needs a complete observation.
#derive(ToJson, FromJson)
pub struct Host {
  side : String
  start_ms : Double
  end_ms : Double
  tailscale : String
  peer : String
  active : Bool?
  endpoint : Int32?
  tx_bytes : Double?
  rx_bytes : Double?
  advertised : Array[Int32]
  system_udp : Array[Int32]?
  rex : String
  rex_udp : Array[Int32]?
  mappings : Array[Mapping]?
  forwarding : Bool?
  relay_port : Int32?
  connections : Int32?
  translated_ports : Array[Int32]?
  original_bytes : Double?
  reply_bytes : Double?
}

///|
#derive(ToJson, FromJson)
pub struct Mapping {
  external : Int32
  internal : Int32
}

///|
fn number(text : StringView) -> Int32? {
  let n = @string.parse_int(text) catch { _ => return None }
  if valid_port(n) {
    Some(n)
  } else {
    None
  }
}

///|
fn port(socket : StringView) -> Int32? {
  guard socket.rev_find(":") is Some(i) else { return None }
  number(socket[i + 1:])
}

///|
/// With -nP, an unconnected lsof name is a wildcard or numeric socket.
fn listener(line : StringView) -> Int32? {
  guard line.strip_prefix("n") is Some(name) && !name.contains("->") else {
    return None
  }
  if name.strip_prefix("*:") is Some(raw) {
    guard number(raw) is Some(p) && raw == p.to_string()[:] else { return None }
    return Some(p)
  }
  let addr = @socket.Addr::parse(name) catch { _ => return None }
  let p = addr.port.to_int()
  if valid_port(p) {
    Some(p)
  } else {
    None
  }
}

///|
fn listeners(result : Result[String, String]) -> Array[Int32]? {
  guard result is Ok(text) else { return None }
  let ports = []
  for line in text.split("\n") {
    if listener(line) is Some(p) && !ports.contains(p) {
      ports.push(p)
    }
  }
  if ports.is_empty() {
    None
  } else {
    ports.sort()
    Some(ports)
  }
}

///|
/// A partial listing cannot establish absence. GenericPortMappingEntry
/// terminates with IGD error 713. Only include this LAN client's mappings.
fn mappings(result : Result[String, String]) -> Array[Mapping]? {
  guard result is Ok(text) else { return None }
  let mut address = ""
  let rows = []
  for line in text.split("\n") {
    if line.has_prefix("Local LAN ip address :") {
      address = line.trim().split(" ").to_array().last().unwrap().to_owned()
    } else if line
      .trim()
      .has_prefix("GetGenericPortMappingEntry() returned 713 ") &&
      address != "" {
      return Some(rows)
    } else if line.contains("UDP") {
      let words = line
        .replace_all(old="\t", new=" ")
        .split(" ")
        .filter(s => s != "")
        .collect()
      guard words is [_, "UDP", rule, ..] &&
        rule.split_once("->") is Some((ext, dest)) &&
        number(ext) is Some(external) &&
        dest.split_once(":") is Some((ip, inside)) &&
        number(inside) is Some(internal) &&
        address != "" else {
        return None
      }
      if ip == address[:] {
        rows.push({ external, internal, })
      }
    }
  }
  None
}

///|
/// A status PID is useful only from the local Unix server.
pub fn rex_status(result : Result[String, String]) -> (String, Int32?) {
  guard result is Ok(text) else { return (failure(result), None) }
  let row = @json.parse(text) catch { _ => Json::null() }
  guard row is { "endpoint": String(endpoint), "pid": Number(pid, ..), .. } &&
    endpoint.has_prefix("unix:") &&
    pid > 0 &&
    pid.to_int().to_double() == pid else {
    return ("invalid", None)
  }
  let state = match row {
    { "tailscale": { "state": "running", .. }, .. } => "running"
    { "tailscale": { "state": String(_), .. }, .. } => "inactive"
    _ => "unknown"
  }
  (state, Some(pid.to_int()))
}

///|
fn failure(result : Result[String, String]) -> String {
  match result {
    Err(reason) => reason
    Ok(_) => "invalid"
  }
}

///|
/// Count original and reply tuples separately. Missing accounting on any
/// tuple makes its total unknown. ASSURED says nothing about byte deltas.
fn connections(
  result : Result[String, String],
  wanted : Int32?,
) -> (Int32?, Array[Int32]?, Double?, Double?) {
  guard result is Ok(text) && wanted is Some(p) else {
    return (None, None, None, None)
  }
  let translated = []
  let mut count = 0
  let mut forward = 0.0
  let mut reverse = 0.0
  let mut complete = true
  for line in text.split("\n") {
    if line.trim().is_empty() {
      continue
    }
    let fields = line.split(" ").to_array()
    fn values(prefix) {
      fields.filter_map(f => f.strip_prefix(prefix))
    }
    guard fields[0] == "udp" &&
      values("dport=") is [first, _] &&
      first == "\{p}" &&
      values("sport=") is [_, reply] &&
      number(reply) is Some(port) &&
      values("src=") is [_, back] &&
      values("dst=") is [dest, _] else {
      return (None, None, None, None)
    }
    if (port != p || back != dest) && !translated.contains(port) {
      translated.push(port)
    }
    count += 1
    let bytes = values("bytes=").filter_map(raw => {
      Some(@string.parse_uint64(raw).to_double()) catch {
        _ => None
      }
    })
    if bytes is [a, b] {
      forward += a
      reverse += b
    } else {
      complete = false
    }
  }
  if complete && count > 0 && valid_count(forward) && valid_count(reverse) {
    (Some(count), Some(translated), Some(forward), Some(reverse))
  } else {
    (Some(count), Some(translated), None, None)
  }
}

///|
fn counter(fields : Map[String, Json], key : String) -> Double? {
  if fields.get(key) is Some(Number(n, ..)) && valid_count(n) {
    Some(n)
  } else {
    None
  }
}

///|
/// Select exactly one visible non-self identity before consulting counters.
/// A name collision, even with the local node, needs a more precise selector.
pub fn project(
  side~ : String,
  start_ms~ : Double,
  end_ms~ : Double,
  peer~ : String,
  status~ : Result[String, String],
  view~ : @discovery.View,
  rex~ : String,
  system_udp~ : Result[String, String],
  rex_udp~ : Result[String, String],
  router~ : Result[String, String],
  forwarding~ : Result[String, String],
  relay_port~ : Int32?,
  conntrack~ : Result[String, String],
) -> Host {
  let (connections, translated_ports, original_bytes, reply_bytes) = connections(
    conntrack, relay_port,
  )
  let host : Host = {
    side,
    start_ms,
    end_ms,
    tailscale: failure(status),
    peer: "unknown",
    active: None,
    endpoint: None,
    tx_bytes: None,
    rx_bytes: None,
    advertised: [],
    system_udp: listeners(system_udp),
    rex,
    rex_udp: listeners(rex_udp),
    mappings: mappings(router),
    forwarding: match forwarding {
      Ok(s) if s.trim() == "1" => Some(true)
      Ok(s) if s.trim() == "0" => Some(false)
      _ => None
    },
    relay_port,
    connections,
    translated_ports,
    original_bytes,
    reply_bytes,
  }
  guard status is Ok(stdout) else { return host }
  match view.observation.scope {
    LoggedOut => return { ..host, tailscale: "logged_out", }
    Unavailable | Denied => return { ..host, tailscale: "unavailable", }
    Invalid => return host
    Visible(_) => ()
  }
  let raw = @json.parse(stdout) catch { _ => return host }
  if raw is { "Self": { "Addrs": Array(addrs), .. }, .. } {
    for addr in addrs {
      if addr is String(socket) &&
        port(socket[:]) is Some(p) &&
        !host.advertised.contains(p) {
        host.advertised.push(p)
      }
    }
  }
  let host = { ..host, tailscale: "running", }
  let matches = view.sightings
    .iter()
    .filter(s => {
      s.key.id == peer || s.name == Some(peer) || s.addresses.contains(peer)
    })
    .collect()
  if matches.length() > 1 {
    return { ..host, peer: "ambiguous", }
  }
  guard matches is [target] &&
    !target.is_self &&
    raw is { "Peer": Object(peers), .. } else {
    return host
  }
  for _, row in peers {
    if row is Object(fields) &&
      fields.get("ID") == Some(Json::string(target.key.id)) {
      return {
        ..host,
        peer: match target.presence {
          Online => "online"
          Offline => "offline"
          Unknown => "visible"
        },
        active: match fields.get("Active") {
          Some(True) => Some(true)
          Some(False) => Some(false)
          _ => None
        },
        endpoint: match fields.get("CurAddr") {
          Some(String(s)) => port(s[:])
          _ => None
        },
        tx_bytes: counter(fields, "TxBytes"),
        rx_bytes: counter(fields, "RxBytes"),
      }
    }
  }
  host
}
