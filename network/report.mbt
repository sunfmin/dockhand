///|
/// One caller-defined pair of machines and one VPN and forwarder per
/// bundle. Ports identify the transport sockets within that pair.
#derive(ToJson, FromJson)
struct Bundle {
  kind : String
  version : Int32
  start_ms : Double
  end_ms : Double
  hosts : FixedArray[Host]
  samples : Array[Row]
}

///|
#derive(ToJson, FromJson)
struct Row {
  source : String
  side : String
  node : String
  a_port : Int32
  b_port : Int32
  start_ms : Double
  end_ms : Double
  id : Int32
  measure : String
  path : String
  value : Double
}

///|
fn valid_count(n : Double) -> Bool {
  n >= 0 && n <= 9007199254740991.0 && n.to_int64().to_double() == n
}

///|
fn window(a : Double, b : Double) -> @evidence.Window? {
  if valid_count(a) && valid_count(b) {
    @evidence.Window::new(a.to_int64(), b.to_int64())
  } else {
    None
  }
}

///|
pub fn diagnose(host : Host) -> @core.Answer {
  report({
    kind: "dockhand.observations",
    version: 1,
    start_ms: host.start_ms,
    end_ms: if host.end_ms > host.start_ms {
      host.end_ms
    } else {
      host.start_ms + 1
    },
    hosts: [host],
    samples: [],
  })
}

///|
pub fn replay(text : String) -> @core.Answer {
  fn refused(code) {
    @core.Answer::refuse(
      code, "Invalid network observations.", "Run dockhand help observations and supply the observations object from network diagnose.",
    )
  }
  let input = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return refused(BadInput)
  }
  guard input is Object(fields) else { return refused(BadInput) }
  if fields.get("kind") != Some(Json::string("dockhand.observations")) {
    return refused(UnknownKind)
  }
  if fields.get("version") != Some(Json::number(1)) {
    return refused(UnknownVersion)
  }
  let data : Bundle = @json.from_json(input) catch {
    _ => return refused(BadInput)
  }
  if ToJson::to_json(data) != input {
    return refused(UnknownField)
  }
  report(data)
}

///|
fn report(data : Bundle) -> @core.Answer {
  fn invalid() {
    @core.Answer::refuse(
      BadInput,
      "Invalid time, endpoint or reading.",
      "Run dockhand help observations and check each interval and value.",
    )
  }
  guard window(data.start_ms, data.end_ms) is Some(span) else {
    return invalid()
  }
  let issues = []
  let directions : Array[Json] = []
  let hosts = []
  for h in data.hosts {
    if !valid_host(h) {
      return invalid()
    }
    if h.start_ms < data.start_ms || h.end_ms > data.end_ms {
      issues.push(@core.Finding::{
        finding: "\{h.side} host outside window",
        fix: "Select a complete interval or resample.",
      })
      continue
    }
    hosts.push(h)
    issues.append(findings(h, check_peer=true))
  }
  hosts.sort_by_key(h => h.start_ms)
  let previous : Map[String, Host] = Map([])
  for h in hosts {
    if previous.get(h.side) is Some(last) {
      drift(last, h, issues)
    }
    previous[h.side] = h
  }
  let groups : Map[(String, Int32, Int32), Array[@evidence.Sample]] = Map([])
  for row in data.samples {
    guard sample(row) is Some(s) else { return invalid() }
    groups.get_or_init((row.node, row.a_port, row.b_port), () => []).push(s)
  }
  for node in ["system", "rex"] {
    if !groups.keys().any(key => key.0 == node) {
      groups[(node, 0, 0)] = []
    }
  }
  for (node, a, b), samples in groups {
    for side in ["a", "b"] {
      let result = @evidence.replay(
        flow(node, side, a, b),
        span,
        "vpn",
        samples,
      )
      directions.push(direction(node, side, a, b, result, issues, hosts))
    }
  }
  Diagnosis(
    report=Json::object({
      "observations": ToJson::to_json(data),
      "directions": Json::array(directions),
      "findings": ToJson::to_json(issues),
    }).stringify(),
  )
}

///|
fn flow(node : String, side : String, a : Int32, b : Int32) -> @evidence.Flow {
  fn endpoint(name, port) -> @evidence.Endpoint {
    {
      node: if node == "rex" {
        Rex(name)
      } else {
        System(name)
      },
      socket: "\{name}:\{port}",
    }
  }
  let first = endpoint("a", a)
  let second = endpoint("b", b)
  if side == "a" {
    { from: first, to: second, }
  } else {
    { from: second, to: first, }
  }
}

///|
fn sample(r : Row, entries~ : Array[String]? = None) -> @evidence.Sample? {
  guard r.source is ("a" | "b" | "relay") &&
    r.side is ("a" | "b") &&
    r.node is ("system" | "rex") &&
    valid_port(r.a_port) &&
    valid_port(r.b_port) &&
    r.id > 0 &&
    window(r.start_ms, r.end_ms) is Some(window) else {
    return None
  }
  let flow = flow(r.node, r.side, r.a_port, r.b_port)
  let path : @evidence.Path? = match r.path {
    "direct" => Some(Direct)
    "udp" if entries is None => Some(UdpForward("udp"))
    name if entries is Some(names) && names.contains(name) =>
      Some(UdpForward(name))
    "derp" => Some(Derp("derp"))
    "unknown" => None
    _ => return None
  }
  let n = r.value
  if !valid_count(n) && !(n == -1 && r.measure is ("probe" | "request")) {
    return None
  }
  let bytes = n.to_int64()
  let rtt_ms = if n == -1 { None } else { Some(n.to_int()) }
  let reading : @evidence.Reading = match (r.measure, path) {
    ("payload", Some(p)) => Payload(p, bytes~)
    ("candidate", Some(p)) if n == 0 => Candidate(p)
    ("probe", Some(p)) if n <= 2147483647 => Probe(p, rtt_ms~)
    ("request", None) if n <= 2147483647 => Request(rtt_ms~)
    ("transfer", None) => Transfer(bytes)
    ("to_vpn", None) => Leg(from=flow.from.socket, to="vpn", bytes~)
    ("from_vpn", None) => Leg(from="vpn", to=flow.to.socket, bytes~)
    ("bypass", None) => Leg(from=flow.from.socket, to=flow.to.socket, bytes~)
    ("denied", None) if n == 0 => Denied
    _ => return None
  }
  Some({ flow, window, id: r.id.to_string(), source: r.source, reading, })
}

///|
fn distribution(d : @evidence.Distribution) -> Json {
  {
    "count": Json::number(d.count.to_double()),
    "median": @core.optional_json(d.median),
    "p95": @core.optional_json(d.p95),
  }
}

///|
fn direction(
  node : String,
  side : String,
  a : Int32,
  b : Int32,
  r : @evidence.Report,
  issues : Array[@core.Finding],
  hosts : Array[Host],
) -> Json {
  fn shown_port(port) {
    @core.optional_json(if port == 0 { None } else { Some(port) })
  }
  let to = if side == "a" { "b" } else { "a" }
  let label = "\{node} \{side} to \{to}"
  let mut path = "unknown"
  let snapshots : Array[Json] = []
  if a == 0 {
    for h in hosts {
      let bytes = if node == "rex" {
        None
      } else if h.side == side {
        h.tx_bytes
      } else {
        h.rx_bytes
      }
      snapshots.push({
        "source": Json::string(h.side),
        "start_ms": Json::number(h.start_ms),
        "end_ms": Json::number(h.end_ms),
        "counter_bytes": @core.optional_json(bytes),
      })
    }
  }
  let events : Array[Json] = []
  for e in r.events {
    let actual = match e.actual {
      Some(Direct) => "direct"
      Some(UdpForward(name)) => name
      Some(Derp(_)) => "derp"
      None => "unknown"
    }
    if actual != "unknown" {
      path = if path == "unknown" || path == actual {
        actual
      } else {
        "varying"
      }
    }
    let vpn = match e.vpn {
      Detour => "detour"
      Suspected => "suspected"
      Bypass => "bypass"
      Conflicting => "conflicting"
      Unknown => "unknown"
    }
    if e.vpn is (Suspected | Conflicting) {
      issues.push({
        finding: "\{label} event \{e.id} VPN evidence is \{vpn}",
        fix: "Align both physical leg counters with the same attempt and compare direct traffic.",
      })
    }
    if e.vpn is Detour {
      let port = if side == "a" { b } else { a }
      issues.push({
        finding: "\{label} event \{e.id} has both VPN legs",
        fix: "Review a DIRECT exception on \{side} for the verified \{to} endpoint port \{port} only. Repeat the same transfer and compare both legs.",
      })
    }
    events.push({
      "id": Json::string(e.id),
      "start_ms": Json::number(e.window.start_ms.to_double()),
      "end_ms": Json::number(e.window.end_ms.to_double()),
      "sources": ToJson::to_json(e.basis.map(s => s.source)),
      "path": Json::string(actual),
      "vpn": Json::string(vpn),
    })
  }
  if path == "unknown" {
    issues.push({
      finding: "\{label} has no agreed payload path",
      fix: "Collect aligned per-transport payload deltas at both ends and replay.",
    })
  }
  if path == "varying" || r.probes_lost > 0 {
    issues.push({
      finding: "\{label} path changes or probe loss",
      fix: "Repeat the transfer and compare the event timeline with probe loss and request p95.",
    })
  }
  {
    "node": Json::string(node),
    "from": Json::string(side),
    "to": Json::string(to),
    "a_port": shown_port(a),
    "b_port": shown_port(b),
    "path": Json::string(path),
    "events": Json::array(events),
    "snapshots": Json::array(snapshots),
    "outside": ToJson::to_json(r.outside),
    "probes_sent": ToJson::to_json(r.probes_sent),
    "probes_lost": ToJson::to_json(r.probes_lost),
    "probe_ms": distribution(r.probe_ms),
    "failed_requests": ToJson::to_json(r.failed_requests),
    "request_ms": distribution(r.request_ms),
    "bytes_per_second": distribution(r.bytes_per_second),
  }
}

///|
/// The caller attributes one controlled exchange to this public listener.
/// Reuse replay's typed sample validation. Mixing sockets, attempts, nodes
/// or time windows would allow an unrelated reply to complete the trial.
pub fn trial(route : @core.Route, text : String, now : Double) -> Bool {
  let input = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return false
  }
  guard input
    is {
      "kind": "dockhand.relay-trial",
      "version": 1,
      "listener": String(listener),
      "target": String(target),
      "observations": raw,
      ..
    } &&
    input is Object(fields) &&
    fields.length() == 5 &&
    listener == route.public_ip + ":" + route.id &&
    target == route.to else {
    return false
  }
  let data : Bundle = @json.from_json(raw) catch { _ => return false }
  guard ToJson::to_json(data) == raw &&
    data.kind == "dockhand.observations" &&
    data.version == 1 &&
    data.hosts.is_empty() &&
    data.samples is [a, b] &&
    a.side != b.side &&
    a.id == b.id &&
    a.a_port == b.a_port &&
    a.b_port == b.b_port &&
    target.has_suffix(":" + a.b_port.to_string()) &&
    data.start_ms >= now - 300000 &&
    data.end_ms <= now else {
    return false
  }
  let node = if route.system == "" { "system" } else { "rex" }
  data.samples.all(row => {
    row.node == node &&
    row.source == "relay" &&
    row.start_ms == data.start_ms &&
    row.end_ms == data.end_ms &&
    sample(row) is Some({ reading: Payload(UdpForward(_), bytes~), .. }) &&
    bytes > 0L
  })
}
