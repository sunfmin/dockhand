///|
test "a visible view uses stable IDs and keeps both address families" {
  let view = @discovery.status(
    source="system",
    at_ms=50,
    exit_code=0,
    stderr="",
    stdout=(
      #|{"BackendState":"Running","CurrentTailnet":{"StableID":"net","Name":"label"},
      #| "Self":{"ID":"one","HostName":"mac","TailscaleIPs":["100.64.0.1","fd00::1"],"Online":true},
      #| "Peer":{"nodekey:example":{"ID":"two","HostName":"mac","Relay":"example","Online":false}}}
    ),
  )
  assert_eq(view.observation, {
    source: "system",
    at_ms: 50,
    scope: Visible("net"),
  })
  assert_eq(view.sightings.length(), 2)
  let here = view.sightings[0]
  assert_eq(here.key, { tailnet: "net", id: "one", })
  assert_true(here.is_self)
  assert_eq(here.presence, Online)
  assert_eq(here.addresses, ["100.64.0.1", "fd00::1"])
  let peer = view.sightings[1]
  assert_false(peer.is_self)
  assert_eq(peer.key.id, "two")
  assert_eq(peer.name, Some("mac"))
  assert_eq(peer.presence, Offline)
}

///|
test "Relay and missing status leave presence unknown and supply no address" {
  let view = @discovery.status(
    source="reader",
    at_ms=10,
    exit_code=0,
    stderr="",
    stdout=(
      #|{"BackendState":"Running","CurrentTailnet":{"StableID":"net"},
      #| "Self":{"ID":"n","Relay":"example","CurAddr":"192.0.2.1:1234","TailscaleIPs":null},"Peer":null}
    ),
  )
  assert_eq(view.sightings.length(), 1)
  let row = view.sightings[0]
  assert_eq(row.presence, Unknown)
  assert_eq(row.name, None)
  assert_eq(row.addresses.length(), 0)
  let plain = @discovery.status(
    source="reader",
    at_ms=10,
    exit_code=0,
    stderr="",
    stdout=(
      #|{"BackendState":"Running","CurrentTailnet":{"StableID":"net"},"Self":{"ID":"n"}}
    ),
  )
  assert_eq(view, plain)
}

///|
test "malformed and ambiguous views cannot invent identities" {
  let base = "{\"BackendState\":\"Running\",\"CurrentTailnet\":{\"StableID\":\"a\"},\"Self\":{\"ID\":\"n\"},"
  for
    stdout in [
      "not json",
      "{}",
      "{\"BackendState\":\"Running\",\"CurrentTailnet\":{\"Name\":\"label\"},\"Self\":{\"ID\":\"n\"}}",
      base + "\"Peer\":{\"key\":{\"HostName\":\"name\"}}}",
      base + "\"Peer\":{\"key\":{\"ID\":\"n\"}}}",
      base + "\"Peer\":{\"key\":{\"ID\":\"  \"}}}",
      base + "\"Peer\":{\"key\":{\"ID\":\"b\",\"TailscaleIPs\":[12]}}}",
      base + "\"Peer\":[]}",
    ] {
    let v = @discovery.status(
      source="reader",
      at_ms=0,
      exit_code=0,
      stderr="",
      stdout~,
    )
    assert_eq(v.observation.scope, Invalid)
    assert_eq(v.sightings.length(), 0)
  }
}

///|
test "failure takes precedence over stale output" {
  let stdout = "{\"BackendState\":\"Stopped\",\"Self\":{\"ID\":\"n\",\"Online\":true}}"
  for
    (exit_code, stderr, expected) in [
      (0, "", @discovery.Unavailable),
      (1, "permission denied", Denied),
      (2, "failed", Unavailable),
    ] {
    let v = @discovery.status(
      source="reader",
      at_ms=0,
      exit_code~,
      stderr~,
      stdout~,
    )
    assert_eq(v.observation.scope, expected)
    assert_eq(v.sightings.length(), 0)
  }
}
