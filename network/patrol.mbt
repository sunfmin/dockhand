///|
/// A single projected observation. A loss needs a sent probe. Failure
/// to start a tool or parse its answer leaves the denominator unchanged.
pub struct Measurement {
  node : String
  metric : String
  state : String
  path : String
  rtt_ms : Double?
  bytes : Double?
  seconds : Double?
  detail : String
}

///|
fn reading(
  node : String,
  metric : String,
  state : String,
  detail~ : Json = Json::null(),
) -> Measurement {
  {
    node,
    metric,
    state,
    path: "none",
    rtt_ms: None,
    bytes: None,
    seconds: None,
    detail: detail.stringify(),
  }
}

///|
/// Keep independent presence and service evidence even without a gateway.
pub fn snapshot(host : Host, view : @discovery.View) -> Array[Measurement] {
  let mapping = match (host.mappings, host.system_udp, host.rex_udp) {
    (Some(maps), Some(a), Some(b)) =>
      if (a + b).all(p => maps.any(m => m.internal == p)) {
        "mapped"
      } else {
        "missing"
      }
    _ => "unknown"
  }
  let rows = [
    reading("local", "tailscale", host.tailscale),
    reading("local", "rex", host.rex),
    reading("local", "mapping", mapping, detail={
      "mappings": @core.optional_json(host.mappings),
      "system_udp": @core.optional_json(host.system_udp),
      "rex_udp": @core.optional_json(host.rex_udp),
      "advertised": ToJson::to_json(host.advertised),
    }),
    reading(
      "local",
      "forwarding",
      match host.forwarding {
        Some(true) => "enabled"
        Some(false) => "disabled"
        None => "unknown"
      },
    ),
  ]
  for r in view.sightings {
    rows.push(
      reading(
        r.key.tailnet + "/" + r.key.id,
        "presence",
        match r.presence {
          Online => "online"
          Offline => "offline"
          Unknown => "unknown"
        },
      ),
    )
  }
  rows
}

///|
/// Active tests take numeric addresses from a fresh view of online peers.
/// Never let a display name or an option reach the command line.
pub fn destinations(view : @discovery.View) -> Map[String, String] {
  let result = Map([])
  for row in view.sightings {
    if row.is_self || row.presence != Online {
      continue
    }
    for ip in row.addresses {
      if overlay_ip(ip) {
        result[row.key.tailnet + "/" + row.key.id] = ip
        break
      }
    }
  }
  result
}

///|
/// Restrict both clients to the overlay. Reject ambiguous octal IPv4.
fn overlay_ip(ip : String) -> Bool {
  if ip.has_prefix("fd7a:115c:a1e0:") {
    return ip.length() <= 39 &&
      ip.iter().all(c => c is ('0'..<='9' | 'a'..<='f' | ':'))
  }
  guard ip.split(".").collect() is ["100", a, b, c] else { return false }
  for part in [a, b, c] {
    let n = @string.parse_int(part, radix=10) catch { _ => return false }
    if n < 0 || n > 255 || n.to_string() != part.to_owned() {
      return false
    }
  }
  let subnet = @string.parse_int(a) catch { _ => return false }
  subnet >= 64 && subnet <= 127
}

///|
/// One tailscale ping. Its via field describes this reply alone.
pub fn probe(node : String, result : Result[String, String]) -> Measurement {
  let base = { ..reading(node, "probe", "invalid"), path: "unknown", }
  guard result is Ok(text) else { return { ..base, state: failure(result), } }
  for line in text.split("\n") {
    if line.has_prefix("ping ") && line.has_suffix(" timed out") {
      return { ..base, state: "lost", }
    }
    guard line.has_prefix("pong from ") &&
      line.split_once(" via ") is Some((_, tail)) &&
      tail.split_once(" in ") is Some((route, duration)) else {
      continue
    }
    let latency = if duration.strip_suffix("ms") is Some(ms) {
      @string.parse_double(ms) catch {
        _ => return base
      }
    } else if duration.strip_suffix("s") is Some(seconds) {
      (@string.parse_double(seconds) catch { _ => return base }) * 1000
    } else {
      return base
    }
    guard latency >= 0 && latency <= 2000 else { return base }
    let path = if route.has_prefix("DERP(") {
      "derp"
    } else if route.has_prefix("peer-relay") {
      "relay"
    } else if port(route) is Some(_) {
      "direct"
    } else {
      "unknown"
    }
    return { ..base, path, state: "reply", rtt_ms: Some(latency), }
  }
  base
}

///|
/// Use delivered TCP bytes and the receiver interval. Neither a partial
/// error report nor the sender's buffered byte count establishes a rate.
pub fn transfer(node : String, result : Result[String, String]) -> Measurement {
  let base = reading(node, "throughput", failure(result))
  guard result is Ok(text) else { return base }
  let data = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return base
  }
  guard data is Object(fields) &&
    fields.get("error") is None &&
    data
    is {
      "end": {
        "sum_received": {
          "bytes": Number(bytes, ..),
          "seconds": Number(seconds, ..),
          ..
        },
        ..
      },
      ..
    } &&
    valid_count(bytes) &&
    bytes > 0 &&
    bytes <= @core.TRANSFER_BYTES.to_double() &&
    seconds >= 0.000001 &&
    seconds <= 5 else {
    return base
  }
  { ..base, state: "measured", bytes: Some(bytes), seconds: Some(seconds), }
}
