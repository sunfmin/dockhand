///|
/// Require two fresh replies and a 20 percent lead to displace a healthy incumbent.
fn displace(
  replies : Int32,
  challenger : Int64,
  current : Int64,
) -> Bool where {
  proof_require: challenger >= 0L &&
  challenger <= 200000L &&
  current >= 0L &&
  current <= 200000L,
  proof_ensure: result => {
    result ==
    (replies >= 2 && challenger < current && challenger * 5L <= current * 4L)
  },
} {
  replies >= 2 && challenger < current && challenger * 5L <= current * 4L
}

///|
/// One caller's observations of entry into b. The pre-change list is
/// immutable across retries. Actual publication and restart are receipts.
#derive(FromJson, ToJson)
priv struct Paths {
  kind : String
  version : Int32
  node : String
  a_port : Int32
  b_port : Int32
  target : String
  now_ms : Double
  can_publish : Bool
  test_a : Bool
  test_b : Bool
  restart : String
  previous : Array[String]
  published : Array[String]
  published_ms : Double
  restarted_ms : Double
  failed : Bool
  entries : Array[Entry]
  samples : Array[Row]
}

///|
#derive(FromJson, ToJson)
priv struct Entry {
  name : String
  endpoint : String
  forward : String
  since_ms : Double
  inbound_ms : Double
  history : Array[Trial]
}

///|
#derive(FromJson, ToJson)
priv struct Trial {
  at_ms : Double
  rtt_ms : Int32
}

///|
/// Use the same listener and target validation as relay deploy. Only
/// a newly allocated fixed listener can be proposed for creation here.
fn Entry::route(e : Entry, target : String) -> @core.Route {
  let parts = e.endpoint.split(":").collect()
  {
    id: parts[1].to_owned(),
    public_ip: parts[0].to_owned(),
    bind: "",
    to: target,
    reporter: "",
    node: "",
    system: "",
    access: "",
    pin: "",
  }
}

///|
/// Validate aliases, timestamps and receipt order before resolving any
/// command. A listener present at baseline can never be ours to remove.
fn Paths::valid(p : Paths) -> Bool {
  fn time(t) {
    valid_count(t) && t <= p.now_ms
  }
  guard p.node is ("system" | "rex") &&
    valid_port(p.a_port) &&
    valid_port(p.b_port) &&
    time(p.now_ms) &&
    p.now_ms > 0 &&
    time(p.published_ms) &&
    time(p.restarted_ms) &&
    (
      p.restart == "none" ||
      (p.node == "rex" && p.restart is ("idle" | "busy" | "unknown"))
    ) &&
    (
      p.restarted_ms == 0 ||
      (
        p.restart != "none" &&
        p.published_ms > 0 &&
        p.restarted_ms >= p.published_ms
      )
    ) &&
    (p.published_ms > 0 || p.published.is_empty()) &&
    !p.entries.is_empty() else {
    return false
  }
  let names = []
  let endpoints = []
  let created = []
  for e in p.entries {
    guard e.name != "" &&
      e.name.length() <= 32 &&
      e.name.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-')) &&
      !(e.name is ("direct" | "derp" | "udp" | "unknown" | "relay" | "varying")) &&
      !names.contains(e.name) &&
      !endpoints.contains(e.endpoint) &&
      @core.endpoint(e.endpoint) is Some(_) &&
      @core.validate(
        Relay(
          verb="deploy",
          route=e.route(p.target),
          confirm=None,
          dry_run=true,
        ),
      )
      is None &&
      e.forward is ("absent" | "existing" | "created" | "denied" | "failed") &&
      time(e.since_ms) &&
      time(e.inbound_ms) &&
      (e.inbound_ms == 0 || e.inbound_ms > e.since_ms) &&
      (e.forward != "absent" || (e.since_ms == 0 && e.inbound_ms == 0)) else {
      return false
    }
    if e.forward == "created" {
      guard e.since_ms > 0 &&
        !created.contains(e.since_ms) &&
        !p.previous.contains(e.name) &&
        (p.published_ms == 0 || e.since_ms < p.published_ms) else {
        return false
      }
      created.push(e.since_ms)
    }
    names.push(e.name)
    endpoints.push(e.endpoint)
    let mut last = 0.0
    for trial in e.history {
      guard time(trial.at_ms) &&
        trial.at_ms > last &&
        trial.rtt_ms >= -1 &&
        trial.rtt_ms <= 60000 else {
        return false
      }
      last = trial.at_ms
    }
  }
  for list in [p.previous, p.published] {
    for i, name in list {
      if !names.contains(name) || list.search_by(x => x == name) != Some(i) {
        return false
      }
    }
  }
  true
}

///|
/// Charge loss separately from successful RTT. Two consecutive misses
/// retire an entry even with an excellent long-run average.
#derive(ToJson)
priv struct Quality {
  name : String
  endpoint : String
  state : String
  sent : Int32
  lost : Int32
  score_ms : Int32?
  streak : Int32
  recent_max_ms : Int32
}

///|
fn Entry::quality(e : Entry, now : Double) -> Quality {
  let mut sum = 0L
  let mut lost = 0
  let mut sent = 0
  let mut streak = 0
  let mut recent = 0
  let mut last = 0
  let mut misses = 0
  let mut latest = 0.0
  for t in e.history {
    if t.at_ms > now {
      break
    }
    if t.at_ms <= e.since_ms || t.at_ms <= now - @core.QUALITY_MS.to_double() {
      continue
    }
    latest = t.at_ms
    sent += 1
    if t.rtt_ms < 0 {
      misses += 1
      lost += 1
      streak = 0
      recent = 0
    } else {
      misses = 0
      sum += t.rtt_ms.to_int64()
      if t.at_ms > now - @core.FRESH_MS.to_double() {
        recent = if streak > 0 && last > t.rtt_ms { last } else { t.rtt_ms }
        streak += 1
      }
    }
    last = t.rtt_ms
  }
  let score_ms = if sent == lost {
    None
  } else {
    Some((sum / (sent - lost).to_int64()).to_int() + 1000 * lost / sent)
  }
  let state = if e.forward is ("denied" | "failed" | "absent") {
    e.forward
  } else if e.inbound_ms > now ||
    e.inbound_ms == 0 ||
    e.inbound_ms <= now - @core.FRESH_MS.to_double() {
    "verify"
  } else if sent == 0 || latest <= now - @core.FRESH_MS.to_double() {
    "stale"
  } else if score_ms is None || misses >= 2 {
    "down"
  } else {
    "ready"
  }
  {
    name: e.name,
    endpoint: e.endpoint,
    state,
    sent,
    lost,
    score_ms,
    streak,
    recent_max_ms: recent,
  }
}

///|
/// Prefer by quality with deterministic ties. A challenger must win
/// on history and both most recent fresh probes. Failover skips the hold.
fn rank(rows : Array[Quality], previous : Array[String]) -> Array[String] {
  let live = rows.filter(q => q.state == "ready")
  live.sort_by_key(q => (q.score_ms.unwrap(), q.name))
  if previous is [first, ..] &&
    live is [best, ..] &&
    first != best.name &&
    live.iter().find_first(q => q.name == first) is Some(old) {
    let score = best.score_ms.unwrap()
    let worst = score.max(best.recent_max_ms)
    if !displace(
        best.streak,
        worst.to_int64(),
        old.score_ms.unwrap().to_int64(),
      ) {
      return [first, ..live.filter(q => q.name != first).map(q => q.name)]
    }
  }
  live.map(q => q.name)
}

///|
/// Evaluate only the supplied snapshot. The caller drives one step at a
/// time and feeds observed effects back, including after interruption.
pub fn plan(text : String) -> @core.Answer {
  fn refuse(code) {
    @core.Answer::refuse(
      code, "Invalid path observations.", "Run dockhand help paths. Check aliases, node, ports, timing and receipts.",
    )
  }
  let input = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return refuse(BadInput)
  }
  guard input is Object(fields) else { return refuse(BadInput) }
  guard fields.get("kind") == Some(Json::string("dockhand.paths")) else {
    return refuse(UnknownKind)
  }
  guard fields.get("version") == Some(Json::number(1)) else {
    return refuse(UnknownVersion)
  }
  let p : Paths = @json.from_json(input) catch { _ => return refuse(BadInput) }
  if ToJson::to_json(p) != input {
    return refuse(UnknownField)
  }
  guard p.valid() else { return refuse(BadInput) }
  let aliases = p.entries.map(e => e.name)
  let samples = []
  for row in p.samples {
    guard row.node == p.node &&
      row.a_port == p.a_port &&
      row.b_port == p.b_port &&
      row.end_ms <= p.now_ms &&
      sample(row, entries=Some(aliases)) is Some(s) else {
      return refuse(BadInput)
    }
    samples.push(s)
  }
  let switched = p.published_ms > 0
  let cutoff = if switched { p.published_ms } else { p.now_ms }
  let rows = p.entries.map(e => e.quality(cutoff))
  let desired = rank(rows, p.previous)
  let findings = []
  let (before, missing, _) = p.measure(
    samples,
    cutoff - @core.FRESH_MS.to_double(),
    cutoff,
    findings,
  )
  let start = if p.restarted_ms > 0 { p.restarted_ms } else { cutoff }
  let (after, pending, failed) = p.measure(
    samples,
    start.max(p.now_ms - @core.FRESH_MS.to_double()),
    p.now_ms,
    findings,
  )
  let rollback = p.rollback()
  let next = p.step(rows, desired, missing, pending, failed)
  Report(
    report=Json::object({
      "kind": "dockhand.path_plan",
      "version": 1,
      "node": Json::string(p.node),
      "evaluation": ToJson::to_json(rows),
      "preferred": @core.optional_json(desired.get(0)),
      "keep": ToJson::to_json(["direct", ..desired, "derp"]),
      "advertised": ToJson::to_json(
        if switched {
          p.published
        } else {
          p.previous
        },
      ),
      "before": Json::array(before),
      "after": Json::array(after),
      "findings": ToJson::to_json(findings),
      "next": next,
      "rollback": Json::array(rollback),
    }).stringify(),
  )
}

///|
/// Use the same event consensus and VPN analysis as network replay.
/// A sample crossing the change boundary qualifies for neither window.
fn Paths::measure(
  p : Paths,
  samples : Array[@evidence.Sample],
  start : Double,
  stop : Double,
  findings : Array[@core.Finding],
) -> (Array[Json], Array[String], Bool) {
  let mut failed = false
  let reports = []
  let missing = []
  for side in ["a", "b"] {
    guard window(start.max(0), stop) is Some(span) else {
      missing.push(side)
      continue
    }
    let r = @evidence.replay(
      flow(p.node, side, p.a_port, p.b_port),
      span,
      "vpn",
      samples,
    )
    failed = failed || r.failed_requests > 0
    if !r.events.iter().any(e => e.actual is Some(_)) {
      missing.push(side)
    }
    reports.push(direction(p.node, side, p.a_port, p.b_port, r, findings, []))
  }
  (reports, missing, failed)
}
