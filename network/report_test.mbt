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
