///|
fn listener(id : String) -> @core.Route {
  {
    id,
    public_ip: "11.0.0.1",
    bind: "",
    to: "",
    reporter: "",
    node: "",
    system: "",
    access: "",
    pin: "",
  }
}

///|
test "listener bounds and public endpoints survive the relay wire format" {
  for
    addr in [
      "0.0.0.0", "127.1.2.3", "10.0.0.3", "224.0.0.1", "255.255.255.255", "172.16.0.2",
      "192.168.1.2", "100.64.0.1", "01.2.3.4", "1.2.3.256", "169.254.1.1", "198.18.0.1",
      "11.0.0.2\n",
    ] {
    assert_eq(@core.endpoint(addr + ":65535"), None)
  }
  for p in ["0", "01", "-1", "65536", "1:2", "1;ls", "123456789123456789"] {
    assert_eq(@core.endpoint("11.0.0.2:" + p), None)
  }
  for port in [1023, 1024, 65535, 65536] {
    let route = { ..listener(port.to_string()), to: "11.0.0.2:1", }
    let req = @core.Request::Relay(
      verb="deploy",
      route~,
      confirm=None,
      dry_run=true,
    )
    assert_eq(@core.validate(req) is None, port == 1024 || port == 65535)
    assert_eq(@core.request(ToJson::to_json(req)), Ok(req))
    assert_contract(req, Owner, audited=true, preview=true)
  }
}

///|
test "Rex needs a unique online stable identity and the system public IP" {
  let system = { ..listener("41000"), to: "11.0.0.2:1000", }
  let rex = { ..listener("41001"), system: "41000", node: "embedded", }
  let peer : Json = {
    "StableID": "embedded",
    "User": 7,
    "Online": true,
    "Endpoints": ["11.0.0.2:2000"],
  }
  let other : Json = {
    "StableID": "other",
    "User": 7,
    "Online": true,
    "Endpoints": ["11.0.0.2:3000"],
  }
  let view : Json = { "SelfNode": { "User": 7 }, "Peers": [other, peer] }
  assert_eq(
    @core.routes([system], "deploy", rex, view, [], []),
    Ok([system, { ..rex, to: "11.0.0.2:2000", }]),
  )
  for
    peers in [
      [peer, peer],
      [other],
      [],
      [
        {
          "StableID": "embedded",
          "User": 8,
          "Online": true,
          "Endpoints": ["11.0.0.2:2000"],
        },
      ],
      [
        {
          "StableID": "embedded",
          "User": 7,
          "Online": false,
          "Endpoints": ["11.0.0.2:2000"],
        },
      ],
      [
        {
          "StableID": "embedded",
          "User": 7,
          "Online": true,
          "Endpoints": ["11.0.0.2:2000", "11.0.0.2:3000"],
        },
      ],
    ] {
    let wrong : Json = {
      "SelfNode": { "User": 7 },
      "Peers": Json::array(peers),
    }
    assert_eq(
      @core.routes(
        [system, { ..rex, to: "11.0.0.2:2000", }],
        "sync",
        listener(""),
        wrong,
        [],
        [],
      ),
      Ok([system, rex]),
    )
  }
  assert_eq(@core.peer_target(view, "embedded", "11.0.0.3"), None)
  assert_true(
    @core.routes([system, rex], "uninstall", system, view, [], []) is Err(_),
  )
  assert_true(
    @core.routes([system], "deploy", { ..rex, id: "41000", }, view, [], [])
    is Err(_),
  )
}

///|
test "relay reports need live authorization and reject loops" {
  let r = { ..listener("41000"), reporter: "reader", node: "machine", }
  let req = { ..listener("41000"), to: "11.0.0.2:31000", }
  let view : Json = {
    "SelfNode": { "User": 1 },
    "Peers": [
      {
        "StableID": "machine",
        "User": 1,
        "Online": true,
        "Endpoints": ["11.0.0.2:31000"],
      },
    ],
  }
  assert_true(@core.routes([r], "report", req, view, [], []) is Err(_))
  assert_true(
    @core.routes([r], "report", req, view, ["reader"], ["11.0.0.2"]) is Err(_),
  )
  assert_true(
    @core.routes(
      [{ ..r, public_ip: "11.0.0.2", }],
      "report",
      req,
      view,
      ["reader"],
      [],
    )
    is Err(_),
  )
  let accepted = { ..r, to: req.to, }
  assert_eq(
    @core.routes([r], "report", req, view, ["reader"], []),
    Ok([accepted]),
  )
  assert_eq(
    @core.routes([accepted], "sync", listener(""), view, [], []),
    Ok([r]),
  )
  assert_true(
    accepted
    .rules()
    .contains(
      "ct original proto-dst 41000 ip daddr 11.0.0.2 udp dport 31000 masquerade",
    ),
  )
}

///|
test "the DERP map needs the reviewed pin and retained defaults" {
  let d = { ..listener("derp"), pin: "abc", }
  let regions : Json = {
    "900": {
      "Nodes": [
        {
          "HostName": "11.0.0.1",
          "CertName": "sha256-raw:abc",
          "DERPPort": 8443,
          "STUNPort": 3478,
        },
      ],
    },
  }
  assert_eq(@core.derp_map(d, { "Regions": regions }), "matched")
  assert_eq(
    @core.derp_map({ ..d, pin: "bad", }, { "Regions": regions }),
    "mismatch",
  )
  assert_eq(
    @core.derp_map(d, { "Regions": regions, "OmitDefaultRegions": true }),
    "defaults_omitted",
  )
  assert_eq(@core.derp_map(d, Json::null()), "unknown")
}

///|
test "relay verbs accept only their own target, reporter and review options" {
  fn valid(verb : String, route : @core.Route, dry_run : Bool) -> Bool {
    @core.validate(Relay(verb~, route~, confirm=None, dry_run~)) is None
  }

  let udp = listener("41000")
  let plain = { ..udp, public_ip: "", }
  let derp = { ..listener("derp"), access: "verified", pin: "a1".repeat(32), }
  let reported = { ..udp, reporter: "delegate", node: "n1", }
  let system = { ..udp, node: "n1", system: "41001", }
  for
    good in [
      derp,
      { ..derp, bind: "10.0.0.1", access: "public", },
      { ..udp, bind: "10.0.0.1", to: "11.0.0.2:1", },
      reported,
      system,
    ] {
    assert_true(valid("deploy", good, true), msg=good.line("deploy"))
  }
  for
    bad in [
      { ..derp, public_ip: "10.0.0.1", },
      { ..derp, bind: "bad", },
      { ..derp, to: "11.0.0.2:1", },
      { ..derp, node: "n1", },
      { ..derp, access: "", },
      { ..derp, pin: "a".repeat(63), },
      { ..derp, pin: "A".repeat(64), },
      udp,
      { ..udp, to: "11.0.0.1:1", },
      { ..udp, bind: "11.0.0.2", to: "11.0.0.2:1", },
      { ..udp, bind: "bad", to: "11.0.0.2:1", },
      { ..udp, to: "11.0.0.2:1", access: "public", },
      { ..reported, to: "11.0.0.2:1", },
      { ..reported, node: "", },
      { ..reported, system: "41001", },
      { ..system, system: "41000", },
      { ..system, system: "1023", },
    ] {
    assert_false(valid("deploy", bad, true), msg=bad.line("deploy"))
  }
  let empty = { ..plain, id: "", }
  let target = { ..plain, to: "11.0.0.2:1", }
  for
    (verb, route, dry_run, want) in [
      ("report", target, true, true),
      ("report", plain, false, false),
      ("report", { ..target, id: "derp", }, false, false),
      ("ls", empty, false, true),
      ("ls", empty, true, false),
      ("ls", plain, false, false),
      ("inspect", plain, false, true),
      ("inspect", { ..plain, id: "derp", }, false, true),
      ("inspect", plain, true, false),
      ("inspect", empty, false, false),
      ("inspect", target, false, false),
      ("inspect", udp, false, false),
      ("sync", empty, true, true),
      ("sync", plain, true, false),
      ("uninstall", plain, true, true),
      ("uninstall", { ..plain, id: "derp", }, true, true),
      ("uninstall", empty, true, false),
      ("other", plain, false, false),
    ] {
    assert_eq(valid(verb, route, dry_run), want, msg=route.line(verb))
  }
}
