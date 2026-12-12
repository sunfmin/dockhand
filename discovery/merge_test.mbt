///|
fn view(
  source : String,
  at_ms : Int64,
  net : String,
  name : String,
) -> @discovery.View {
  @discovery.status(
    source~,
    at_ms~,
    exit_code=0,
    stderr="",
    stdout=(
      $|{"BackendState":"Running","CurrentTailnet":{"StableID":"\{net}"},
      $| "Self":{"ID":"node","HostName":"\{name}","Online":true,"TailscaleIPs":["fd00::1"]}}
    ),
  )
}

///|
test "same names and IDs across tailnets need machine evidence" {
  let system = view("system", 10, "a", "mac")
  let rex = view("rex", 11, "b", "mac")
  let separate = @discovery.merge(
    [system, rex],
    links=[],
    since_ms=10,
    now_ms=11,
  )
  assert_eq(separate.nodes.length(), 2)
  assert_eq(separate.links.length(), 0)
  for evidence in [@discovery.LocalService, Confirmed] {
    let link : @discovery.SameMachine = {
      a: { tailnet: "a", id: "node", },
      b: { tailnet: "b", id: "node", },
      evidence,
      source: "observer",
      at_ms: 11,
    }
    let joined = @discovery.merge(
      [system, rex],
      links=[link],
      since_ms=10,
      now_ms=11,
    )
    assert_eq(joined.links, [link])
    assert_eq(joined.nodes, separate.nodes)
  }
}

///|
test "an expired attestation cannot link fresh nodes" {
  let a = view("system", 10, "a", "desk")
  let b = view("rex", 10, "b", "agent")
  let pair : @discovery.SameMachine = {
    a: a.sightings[0].key,
    b: b.sightings[0].key,
    evidence: LocalService,
    source: "observer",
    at_ms: 9,
  }
  let links = [
    pair,
    { ..pair, at_ms: 11, },
    { ..pair, at_ms: 10, source: " ", },
    { ..pair, at_ms: 10, a: pair.b, },
  ]
  assert_eq(
    @discovery.merge([a, b], links~, since_ms=10, now_ms=10).links.length(),
    0,
  )
  assert_eq(
    @discovery.merge([b], links=[pair], since_ms=9, now_ms=10).links.length(),
    0,
  )
}

///|
test "a rename keeps identity and the newest report across observers" {
  let old = view("system", 10, "a", "first")
  let renamed = view("system", 13, "a", "last")
  let remote = @discovery.status(
    source="other",
    at_ms=12,
    exit_code=0,
    stderr="",
    stdout=(
      #|{"BackendState":"Running","CurrentTailnet":{"StableID":"a"},"Self":{"ID":"remote"},
      #| "Peer":{"rotated":{"ID":"node","HostName":"middle","Online":false,"TailscaleIPs":["100.64.0.1"]}}}
    ),
  )
  for views in [[renamed, remote, old], [old, remote, renamed]] {
    let snapshot = @discovery.merge(views, links=[], since_ms=10, now_ms=13)
    assert_eq(snapshot.attempts.length(), 2)
    assert_eq(snapshot.nodes.length(), 2)
    let node = snapshot.nodes
      .iter()
      .filter(n => n.key.id == "node")
      .next()
      .unwrap()
    assert_eq(node.name, Some("last"))
    assert_eq(snapshot.presence(node.key), Online)
    assert_eq(node.paths.length(), 2)
    let peer = node.paths
      .iter()
      .filter(p => !p.sighting.is_self)
      .next()
      .unwrap()
    assert_eq(peer.observation, remote.observation)
    assert_eq(peer.sighting.presence, Offline)
    assert_eq(peer.sighting.addresses, ["100.64.0.1"])
  }
}

///|
test "missing and invisible nodes are unknown after a newer attempt" {
  let previous = view("system", 10, "a", "desk")
  let key = previous.sightings[0].key
  let denied = @discovery.status(
    source="system",
    at_ms=11,
    exit_code=1,
    stdout="",
    stderr="permission denied",
  )
  let hidden = view("system", 11, "b", "desk")
  for newer in [denied, hidden] {
    let snapshot = @discovery.merge(
      [newer, previous],
      links=[],
      since_ms=10,
      now_ms=11,
    )
    assert_eq(snapshot.attempts, [newer.observation])
    assert_eq(snapshot.presence(key), Unknown)
  }
  for at in [9L, 12L] {
    let outside = view("system", at, "a", "desk")
    let snapshot = @discovery.merge([outside], links=[], since_ms=10, now_ms=11)
    assert_eq(snapshot.attempts, [outside.observation])
    assert_eq(snapshot.nodes.length(), 0)
    assert_eq(snapshot.presence(key), Unknown)
  }
}

///|
test "duplicate snapshots cannot multiply paths or roll back a rename" {
  @quickcheck.check(fn(offset : Int32) {
    let at = offset.to_int64()
    let prior = view("system", at, "net", "old")
    let latest = view("system", at + 1, "net", "new")
    let snapshot = @discovery.merge(
      [prior, latest, latest, prior],
      links=[],
      since_ms=at,
      now_ms=at + 1,
    )
    snapshot.nodes.length() == 1 &&
    snapshot.nodes[0].name == Some("new") &&
    snapshot.nodes[0].paths.length() == 1
  })
}
