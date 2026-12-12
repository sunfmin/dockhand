///|
let outbound : @evidence.Flow = {
  from: { node: Rex("net/a"), socket: "local", },
  to: { node: Rex("net/b"), socket: "tokyo", },
}

///|
fn span(a : Int64, b : Int64) -> @evidence.Window {
  @evidence.Window::new(a, b).unwrap()
}

///|
fn sample(
  reading : @evidence.Reading,
  flow~ : @evidence.Flow = outbound,
  window~ : @evidence.Window = span(100, 600),
  id~ : String = "one",
  source~ : String = "local",
) -> @evidence.Sample {
  { flow, window, id, source, reading, }
}

///|
fn replay(
  rows : Array[@evidence.Sample],
  flow~ : @evidence.Flow = outbound,
) -> @evidence.Report {
  @evidence.replay(flow, span(100, 1100), "us", rows)
}

///|
let first : @evidence.Sample = sample(Leg(from="local", to="us", bytes=220))

///|
let second : @evidence.Sample = sample(
  Leg(from="us", to="tokyo", bytes=200),
  source="egress",
)

///|
let bypass : @evidence.Sample = sample(Leg(from="local", to="tokyo", bytes=200))

///|
test "a detour needs both directed legs through the same VPN endpoint" {
  let event = replay([first, second]).events[0]
  assert_eq(event.vpn, Detour)
  assert_eq(event.basis, [first, second])
  assert_eq(replay([bypass]).events[0].vpn, Bypass)
  assert_eq(replay([first, bypass, second]).events[0].vpn, Conflicting)
  assert_eq(replay([first, bypass]).events[0].vpn, Conflicting)
  assert_eq(replay([second, bypass]).events[0].vpn, Conflicting)
  assert_eq(replay([first]).events[0].vpn, Suspected)
  assert_eq(replay([second]).events[0].vpn, Suspected)
}

///|
test "the timeline preserves a switch from UDP to DERP" {
  let rows = [
    sample(Payload(Derp("region"), bytes=100), window=span(600, 1100)),
    sample(Candidate(Direct)),
    sample(Payload(UdpForward("tokyo"), bytes=400)),
  ]
  let report = replay(rows)
  assert_eq(report.events.length(), 2)
  assert_eq(report.events[0].actual, Some(UdpForward("tokyo")))
  assert_eq(report.events[1].actual, Some(Derp("region")))
}

///|
test "overlapping labels count once and failures stay out of latency" {
  let request = sample(Request(rtt_ms=Some(31)))
  let transfer = sample(Transfer(1000))
  let report = replay([
    request,
    request,
    transfer,
    transfer,
    sample(Probe(Direct, rtt_ms=Some(7))),
    sample(Request(rtt_ms=None), id="fail"),
    sample(Request(rtt_ms=Some(22)), id="second"),
    sample(Probe(Direct, rtt_ms=None), id="miss"),
    sample(Probe(Direct, rtt_ms=Some(8)), id="ping"),
    sample(Probe(Direct, rtt_ms=Some(8)), id="ping", source="mirror"),
    sample(Transfer(2000), id="bulk", window=span(100, 1100)),
  ])
  assert_eq(report.window, span(100, 1100))
  assert_eq(report.flow, outbound)
  assert_eq(report.events.length(), 6)
  assert_eq(report.probes_sent, 2)
  assert_eq(report.probes_lost, 1)
  assert_eq(report.probe_ms.count, 1)
  assert_eq(report.probe_ms.median, Some(8.0))
  assert_eq(report.failed_requests, 1)
  assert_eq(report.request_ms.count, 2)
  assert_eq(report.request_ms.median, Some(26.5))
  assert_eq(report.request_ms.p95, Some(31.0))
  assert_eq(report.bytes_per_second.count, 2)
  assert_eq(report.bytes_per_second.median, Some(2000.0))
}

///|
test "tail latency uses nearest rank even with an outlier" {
  let rows = Array::makei(20, i => {
    sample(Request(rtt_ms=Some(20 - i)), id=i.to_string())
  })
  let stats = replay(rows).request_ms
  assert_eq(stats.median, Some(10.5))
  assert_eq(stats.p95, Some(19.0))
}

///|
test "asymmetric Rex traffic stays separate from the system node and other sockets" {
  let inbound : @evidence.Flow = { from: outbound.to, to: outbound.from, }
  let system : @evidence.Flow = {
    ..outbound,
    from: { ..outbound.from, node: System("net/a"), },
  }
  let ipv6 : @evidence.Flow = {
    ..inbound,
    from: { ..inbound.from, socket: "[2001:db8::1]:443", },
  }
  let rows = [
    sample(Payload(UdpForward("tokyo"), bytes=500)),
    sample(Payload(Direct, bytes=350), flow=ipv6),
    sample(Payload(Derp("region"), bytes=9), flow=system),
    sample(Leg(from="tokyo", to="us", bytes=200), flow=inbound),
    sample(Leg(from="us", to="local", bytes=190), flow=inbound),
  ]
  let sent = replay(rows).events[0]
  assert_eq(sent.actual, Some(UdpForward("tokyo")))
  assert_eq(sent.vpn, Unknown)
  assert_eq(sent.basis.length(), 1)
  assert_eq(replay(rows, flow=ipv6).events[0].actual, Some(Direct))
  assert_eq(replay(rows, flow=system).events[0].actual, Some(Derp("region")))
  let received = replay(rows, flow=inbound).events[0]
  assert_eq(received.vpn, Detour)
  assert_eq(received.actual, None)
}

///|
test "probes and candidates alone never prove payload" {
  let ping = sample(Probe(Direct, rtt_ms=Some(12)))
  let report = replay([
    sample(Candidate(UdpForward("tokyo"))),
    ping,
    sample(Payload(Direct, bytes=0)),
    sample(Leg(from="local", to="tokyo", bytes=0)),
  ])
  let event = report.events[0]
  assert_eq(event.actual, None)
  assert_eq(event.vpn, Unknown)
  assert_eq(event.basis[1], ping)
  assert_eq(report.probes_sent, 1)
  assert_eq(report.probes_lost, 0)
  assert_eq(report.probe_ms.p95, Some(12.0))
  assert_eq(report.request_ms.count, 0)
  assert_eq(report.bytes_per_second.median, None)
}

///|
test "stale samples and permission denial leave the path unknown" {
  let report = replay([
    sample(Payload(Direct, bytes=1024), window=span(0, 100)),
    sample(Request(rtt_ms=Some(9)), window=span(99, 101)),
    sample(Probe(Direct, rtt_ms=None), window=span(1100, 1200)),
    sample(Transfer(100), window=span(1000, 1101)),
    sample(Denied, source="router"),
  ])
  assert_eq(report.outside, 4)
  assert_eq(report.events.length(), 1)
  let event = report.events[0]
  assert_eq(event.basis, [sample(Denied, source="router")])
  assert_eq(event.actual, None)
  assert_eq(event.vpn, Unknown)
  assert_eq(report.probes_sent, 0)
  assert_eq(report.request_ms.median, None)
  assert_eq(report.bytes_per_second.p95, None)
  assert_eq(replay([]).events.length(), 0)
}

///|
test "mismatched legs and unrelated traffic cannot complete a detour" {
  for
    other in [
      sample(Leg(from="us", to="elsewhere", bytes=1)),
      sample(Leg(from="tokyo", to="us", bytes=1)),
      sample(Leg(from="another", to="tokyo", bytes=1)),
      { ..second, window: span(599, 1100), },
      { ..second, id: "unrelated", },
      sample(Leg(from="us", to="tokyo", bytes=0)),
    ] {
    let report = replay([first, other])
    for event in report.events {
      assert_eq(event.vpn, Suspected)
    }
  }
  for via in ["", "local", "tokyo"] {
    assert_eq(
      @evidence.replay(outbound, span(100, 1100), via, [first, second]).events[0].vpn,
      Unknown,
    )
  }
}

///|
test "conflicting observations and invalid measurements cannot imply success" {
  let report = replay([
    sample(Payload(Direct, bytes=9)),
    sample(Payload(Derp("region"), bytes=1)),
    sample(Request(rtt_ms=None)),
    sample(Request(rtt_ms=Some(19))),
    sample(Transfer(-10)),
    sample(Request(rtt_ms=Some(-1)), id="invalid"),
    sample(Probe(Direct, rtt_ms=None), id="miss"),
  ])
  assert_eq(report.request_ms.count, 0)
  assert_eq(report.failed_requests, 0)
  assert_eq(report.probe_ms.count, 0)
  assert_eq(report.probes_lost, 1)
  assert_eq(report.bytes_per_second.count, 0)
  assert_eq(report.events.length(), 3)
  for event in report.events {
    assert_eq(event.actual, None)
  }
}

///|
test "an absent correlation id cannot link independent observations" {
  let report = replay([{ ..first, id: "", }, { ..second, id: "", }])
  assert_eq(report.events.length(), 0)
  assert_eq(report.unidentified, 2)
}

///|
test "replaying duplicate views preserves statistics at window boundaries" {
  assert_eq(@evidence.Window::new(-1, 1), None)
  assert_eq(@evidence.Window::new(1, 1), None)
  assert_eq(@evidence.Window::new(2, 1), None)
  @quickcheck.check(fn(values : Array[Bool]) {
    let rows = Array::makei(values.length(), i => {
      let rtt = if values[i] { Some(0) } else { None }
      sample(
        Probe(Direct, rtt_ms=rtt),
        id=i.to_string(),
        window=span(100, 1100),
      )
    })
    let once = replay(rows)
    let twice = replay(rows + rows)
    once.probes_sent == values.length() &&
    twice.probes_sent == once.probes_sent &&
    twice.probes_lost + twice.probe_ms.count == twice.probes_sent &&
    twice.probe_ms == once.probe_ms
  })
}

///|
test "overlapping probe and request views with different bounds count once" {
  let report = replay([
    sample(Probe(Direct, rtt_ms=Some(8)), window=span(100, 200)),
    sample(Request(rtt_ms=Some(45)), window=span(101, 250)),
    sample(Request(rtt_ms=Some(45)), window=span(100, 251)),
    sample(
      Probe(Direct, rtt_ms=Some(12)),
      id="independent",
      window=span(100, 200),
    ),
  ])
  assert_eq(report.probes_sent, 1)
  assert_eq(report.probe_ms.median, Some(12.0))
  assert_eq(report.request_ms.count, 1)
  assert_eq(report.request_ms.median, Some(45.0))
}
