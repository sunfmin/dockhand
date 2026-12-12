///|
/// Replay one direction over a caller-selected freshness window. Only
/// complete intervals count. A shared event id joins views, never endpoints
/// or windows. Supply the VPN socket to check, or "" if unknown.
/// When one attempt has probe and business labels, count it as business.
/// Conflicting readings of one measure leave that measure unknown.
pub fn replay(
  flow : Flow,
  window : Window,
  vpn_endpoint : String,
  samples : Array[Sample],
) -> Report {
  let groups : Map[(Window, String), Array[Sample]] = Map([])
  let attempts : Map[String, Array[Sample]] = Map([])
  let mut outside = 0
  let mut unidentified = 0
  for sample in samples {
    if sample.flow != flow {
      continue
    }
    if sample.window.start_ms < window.start_ms ||
      sample.window.end_ms > window.end_ms {
      outside += 1
      continue
    }
    if sample.id == "" ||
      sample.source == "" ||
      !identified(flow.from) ||
      !identified(flow.to) {
      unidentified += 1
      continue
    }
    attempts.get_or_init(sample.id, () => []).push(sample)
    groups.get_or_init((sample.window, sample.id), () => []).push(sample)
  }
  let probes : Array[Double] = []
  let requests : Array[Double] = []
  let rates : Array[Double] = []
  let mut lost = 0
  let mut failed = 0
  // Two sources can timestamp the same attempt differently. Its RTT
  // counts once, while a rate needs agreement on the interval too.
  for _, rows in attempts {
    let probe = []
    let request = []
    let transfer = []
    for row in rows {
      match row.reading {
        Probe(_, rtt_ms~) => probe.push(rtt_ms)
        Request(rtt_ms~) => request.push(rtt_ms)
        Transfer(bytes) => transfer.push((bytes, row.window))
        Payload(_, ..) | Candidate(_) | Leg(..) | Denied => ()
      }
    }
    if request.is_empty() && transfer.is_empty() {
      lost += latency(probe, probes)
    } else {
      failed += latency(request, requests)
      if consensus(transfer) is Some((bytes, span)) && bytes > 0L {
        rates.push(
          bytes.to_double() * 1000.0 / (span.end_ms - span.start_ms).to_double(),
        )
      }
    }
  }
  let events : Array[Event] = []
  for key, rows in groups {
    let (span, id) = key
    let paths = rows.filter_map(row => {
      match row.reading {
        Payload(path, bytes~) if bytes > 0L => Some(path)
        _ => None
      }
    })
    events.push({
      window: span,
      id,
      actual: consensus(paths),
      vpn: physical_route(flow, vpn_endpoint, rows),
      basis: FixedArray::makei(rows.length(), i => rows[i]),
    })
  }
  events.sort_by((a, b) => {
    let order = Compare::compare(a.window, b.window)
    if order == 0 {
      a.id.compare(b.id)
    } else {
      order
    }
  })
  {
    flow,
    window,
    vpn_endpoint,
    events: FixedArray::makei(events.length(), i => events[i]),
    outside,
    unidentified,
    probes_sent: probes.length() + lost,
    probes_lost: lost,
    probe_ms: distribution(probes),
    failed_requests: failed,
    request_ms: distribution(requests),
    bytes_per_second: distribution(rates),
  }
}

///|
/// Collapse duplicate views without picking a winner by arrival order.
fn[T : Eq] consensus(values : Array[T]) -> T? {
  if values.get(0) is Some(value) && values.all(v => v == value) {
    Some(value)
  } else {
    None
  }
}

///|
/// Record a valid RTT and return the number of explicit failures.
fn latency(rows : Array[Int32?], successes : Array[Double]) -> Int32 {
  match consensus(rows) {
    Some(None) => 1
    Some(Some(ms)) if ms >= 0 => {
      successes.push(ms.to_double())
      0
    }
    _ => 0
  }
}

///|
/// The input is private to replay. Sort it in place. For n samples,
/// ceil(0.95 n) is n - floor(n/20), avoiding a count multiplication.
fn distribution(values : Array[Double]) -> Distribution {
  let count = values.length()
  guard count > 0 else { return { count, median: None, p95: None, } }
  values.sort()
  let median = (values[(count - 1) / 2] + values[count / 2]) / 2.0
  { count, median: Some(median), p95: Some(values[count - count / 20 - 1]), }
}

///|
/// A missing endpoint must not act as a wildcard across nodes or ports.
fn identified(endpoint : Endpoint) -> Bool {
  match endpoint.node {
    System(id) | Rex(id) => id != "" && endpoint.socket != ""
  }
}
