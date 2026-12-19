///|
test "relay trial rejects duplicate listeners even when the last one matches" {
  let route : @core.Route = {
    id: "41000",
    public_ip: "11.0.0.1",
    bind: "10.0.0.1",
    to: "11.0.0.2:5000",
    node: "",
    system: "",
    reporter: "",
    access: "",
    pin: "",
  }
  let trial =
    #|{"kind":"dockhand.relay-trial","version":1,"listener":"11.0.0.1:41000","target":"11.0.0.2:5000",
    #|"observations":{"kind":"dockhand.observations","version":1,"hosts":[],"start_ms":10,"end_ms":20,"samples":[
    #|{"source":"relay","node":"system","side":"a","a_port":4000,"b_port":5000,"id":1,"start_ms":10,"end_ms":20,"measure":"payload","path":"udp","value":7},
    #|{"source":"relay","node":"system","side":"b","a_port":4000,"b_port":5000,"id":1,"start_ms":10,"end_ms":20,"measure":"payload","path":"udp","value":8}]}}
  assert_true(@network.trial(route, trial, 20))
  let duplicate = trial.replace(
    old="\"listener\":",
    new="\"listener\":\"11.0.0.1:41001\",\"listener\":",
  )
  assert_false(@network.trial(route, duplicate, 20))
}

///|
test "replay joins reverse counters and compares Rex listeners on the same side in time order" {
  let data =
    #|{"kind":"dockhand.observations","version":1,"start_ms":1,"end_ms":40,"hosts":[
    #|{"side":"a","start_ms":20,"end_ms":30,"tailscale":"running","peer":"online","rex":"running","advertised":[],"rex_udp":[4200],"tx_bytes":20},
    #|{"side":"b","start_ms":10,"end_ms":15,"tailscale":"running","peer":"online","rex":"running","advertised":[],"rex_udp":[5100],"rx_bytes":9},
    #|{"side":"a","start_ms":1,"end_ms":4,"tailscale":"running","peer":"online","rex":"running","advertised":[],"rex_udp":[4100],"tx_bytes":8},
    #|{"side":"b","start_ms":41,"end_ms":45,"tailscale":"running","peer":"online","rex":"running","advertised":[],"rex_udp":[5555]}],"samples":[]}
  let answer = ToJson::to_json(@network.replay(data))
  assert_true(answer.stringify().contains("a rex UDP port drift"))
  assert_false(answer.stringify().contains("b rex UDP port drift"))
  assert_true(answer.stringify().contains("outside window"))
  guard answer is { "directions": Array(ds), .. } else {
    fail("missing directions")
  }
  assert_true(
    ds.any(d => {
      d
      is {
        "node": "system",
        "from": "a",
        "path": "unknown",
        "snapshots": [
          { "source": "a", "counter_bytes": 8, .. },
          { "source": "b", "counter_bytes": 9, .. },
          { "source": "a", "counter_bytes": 20, .. },
        ],
        ..
      }
    }),
  )
  let invalid = data.replace_all(old="5555", new="0")
  assert_eq(@network.replay(invalid).exit_code().get(), 14)
  let extra = data.replace_all(old="\"tx_bytes\":8", new="\"private\":8")
  assert_eq(@network.replay(extra).exit_code().get(), 35)
}

///|
test "only timed out sends count as loss and a submillisecond reply still counts" {
  for
    result in [
      Err("denied"),
      Ok("invalid"),
      Ok("pong from a via DERP(test) in -1ms"),
    ] {
    let r = @network.probe("net/n", result)
    assert_true(r.rtt_ms is None && r.state != "lost")
  }
  let reply = @network.probe(
    "net/n",
    Ok("pong from a via peer-relay(test) in 0s"),
  )
  assert_eq((reply.path, reply.rtt_ms), ("relay", Some(0.0)))
  let slow = @network.probe("net/n", Ok("pong from a via DERP(test) in 1.25s"))
  assert_eq(slow.rtt_ms, Some(1250.0))
  for
    text in [
      (
        #|{"end":{"sum_received":{"bytes":1048577,"seconds":1}}}
      ),
      (
        #|{"end":{"sum_received":{"bytes":1,"seconds":0}}}
      ),
      (
        #|{"end":{"sum_sent":{"bytes":1000,"seconds":1}}}
      ),
    ] {
    assert_eq(@network.transfer("net/n", Ok(text)).state, "invalid")
  }
}

///|
test "patrol snapshots host and peer states and restricts destinations to overlay IPs" {
  let status =
    #|{"BackendState":"Running","CurrentTailnet":{"StableID":"net"},
    #|"Self":{"ID":"self","Online":true,"TailscaleIPs":["100.64.0.1"]},
    #|"Peer":{
    #|"k1":{"ID":"v4","Online":true,"TailscaleIPs":["-c","192.168.1.1","100.63.0.1","100.128.0.1","100.064.0.2","100.64.256.1","100.64.0.x","100.64.0.2","100.64.0.9"]},
    #|"k2":{"ID":"v6","Online":true,"TailscaleIPs":["fd7a:115c:a1e0:BAD","fd7a:115c:a1e0:0000:0000:0000:0000:0000:1","fd7a:115c:a1e0::2"]},
    #|"k3":{"ID":"bad","Online":true,"TailscaleIPs":["10.0.0.1"]},
    #|"k4":{"ID":"off","Online":false,"TailscaleIPs":["100.64.0.4"]},
    #|"k5":{"ID":"unk","TailscaleIPs":["100.64.0.5"]}}}
  let view = @discovery.status(
    source="a",
    at_ms=1L,
    exit_code=0,
    stdout=status,
    stderr="",
  )
  assert_eq(@network.destinations(view), {
    "net/v4": "100.64.0.2",
    "net/v6": "fd7a:115c:a1e0::2",
  })
  fn host(mappings : Json?, forwarding : Bool?) -> @network.Host raise {
    let fields : Map[String, Json] = {
      "side": "a",
      "start_ms": 1,
      "end_ms": 2,
      "tailscale": "running",
      "peer": "online",
      "advertised": [4100],
      "system_udp": [4100],
      "rex": "running",
      "rex_udp": [4200],
    }
    if mappings is Some(value) {
      fields["mappings"] = value
    }
    if forwarding is Some(value) {
      fields["forwarding"] = Json::boolean(value)
    }
    @json.from_json(Json::object(fields))
  }
  let mapped = @network.snapshot(
    host(
      Some([
        { "external": 6100, "internal": 4100 },
        { "external": 6200, "internal": 4200 },
      ]),
      Some(true),
    ),
    view,
  )
  let summary = mapped.map(m => (m.node, m.metric, m.state))
  assert_eq(summary[:4].to_owned(), [
    ("local", "tailscale", "running"),
    ("local", "rex", "running"),
    ("local", "mapping", "mapped"),
    ("local", "forwarding", "enabled"),
  ])
  assert_eq(@json.parse(mapped[2].detail), {
    "mappings": [
      { "external": 6100, "internal": 4100 },
      { "external": 6200, "internal": 4200 },
    ],
    "system_udp": [4100],
    "rex_udp": [4200],
    "advertised": [4100],
  })
  assert_true(summary.contains(("net/self", "presence", "online")))
  assert_true(summary.contains(("net/off", "presence", "offline")))
  assert_true(summary.contains(("net/unk", "presence", "unknown")))
  let missing = @network.snapshot(
    host(Some([{ "external": 6100, "internal": 4100 }]), Some(false)),
    view,
  )
  assert_eq((missing[2].state, missing[3].state), ("missing", "disabled"))
  let unknown = @network.snapshot(host(None, None), view)
  assert_eq((unknown[2].state, unknown[3].state), ("unknown", "unknown"))
}
