///|
test "firewall range, source and snapshot validation fail closed" {
  let op : @core.HostOp = {
    verb: "firewall",
    port: "41000",
    source: "11.0.0.3/32",
    site: { provider: "", instance: "", region: "", public_ip: "", peer: "", },
    evidence: None,
    dry_run: false,
    confirm: None,
  }
  let req = @core.Request::RelayHost(op)
  assert_eq(@core.request(ToJson::to_json(req)), Ok(req))
  assert_contract(req, Owner, audited=true)
  for source in ["", "0.0.0.0/32", "11.0.0.3/24", "1.1.1.1", "10.0.0.1/32"] {
    assert_true(@core.validate(RelayHost({ ..op, source, })) is Some(_))
  }
  for
    (ports, source, want) in [
      ("20-40999,41001-65535", "0.0.0.0/0", "missing"),
      ("41000-65535", "0.0.0.0/0", "present"),
      ("1-41000", "11.0.0.3/32", "present"),
      ("41000,41001", "11.0.0.4/32", "conflict"),
      ("ALL", "11.0.0.1/24", "conflict"),
      ("41001-41000", "0.0.0.0/0", "unknown"),
      ("1-65536", "0.0.0.0/0", "unknown"),
      ("0-41000", "0.0.0.0/0", "unknown"),
      ("41000,", "0.0.0.0/0", "unknown"),
    ] {
    let rule : Json = {
      "Protocol": "UDP",
      "Action": "ACCEPT",
      "Port": Json::string(ports),
      "CidrBlock": Json::string(source),
    }
    assert_eq(
      op.firewall({
        "TotalCount": 1,
        "FirewallVersion": 9,
        "FirewallRuleSet": [rule],
      }).0,
      want,
    )
    assert_true(
      op.firewall(
        { "TotalCount": 1, "FirewallVersion": 9, "FirewallRuleSet": [rule] },
        exact=true,
      ).0 !=
      "present",
    )
    assert_eq(
      op.firewall({
        "TotalCount": 2,
        "FirewallVersion": 9,
        "FirewallRuleSet": [rule],
      }).0,
      "unknown",
    )
  }
}

///|
test "relay site manual and capacity project safe readings and fail closed on bad shapes" {
  let lh : @core.RelaySite = {
    provider: "lighthouse",
    public_ip: "11.0.0.1",
    peer: "personal",
    instance: "lhins-test",
    region: "ap-test",
  }
  let vmiss : @core.RelaySite = {
    ..lh,
    provider: "vmiss",
    instance: "",
    region: "",
  }
  let other : @core.RelaySite = { ..vmiss, provider: "manual", }
  assert_true(
    lh.manual().contains("Open Lighthouse in ap-test and select lhins-test."),
  )
  assert_true(vmiss.manual().contains("app.vmiss.com"))
  assert_true(
    other
    .manual()
    .contains("Open the provider console and select this instance."),
  )
  for site in [lh, vmiss, other] {
    assert_true(site.manual().contains("Do not renew or change access."))
  }
  let info : Json = {
    "ExpiredTime": "2030-01-01T00:00:00Z",
    "RenewFlag": "NOTIFY_AND_MANUAL_RENEW",
    "InternetAccessible": { "InternetMaxBandwidthOut": 30 },
  }
  let traffic : Json = {
    "InstanceTrafficPackageSet": [
      {
        "InstanceId": "lhins-test",
        "TrafficPackageSet": [
          {
            "TrafficUsed": 0,
            "TrafficPackageTotal": 9007199254740991.0,
            "TrafficPackageRemaining": 100,
            "TrafficOverflow": 0,
            "StartTime": "2026-01-01",
            "EndTime": "2026-02-01",
          },
          {
            "TrafficUsed": -1,
            "TrafficPackageTotal": 1.5,
            "TrafficPackageRemaining": 9007199254740992.0,
            "TrafficOverflow": "0",
            "StartTime": "",
            "EndTime": 123,
          },
        ],
      },
    ],
  }
  assert_eq(lh.capacity(info, traffic, "4"), {
    "relay_host": "capacity",
    "provider": "lighthouse",
    "traffic": [
      {
        "used_bytes": 0,
        "total_bytes": 9007199254740991.0,
        "remaining_bytes": 100,
        "overflow_bytes": 0,
        "start": "2026-01-01",
        "end": "2026-02-01",
      },
      {
        "used_bytes": "unknown",
        "total_bytes": "unknown",
        "remaining_bytes": "unknown",
        "overflow_bytes": "unknown",
        "start": "unknown",
        "end": "unknown",
      },
    ],
    "expires": "2030-01-01T00:00:00Z",
    "renewal": "NOTIFY_AND_MANUAL_RENEW",
    "bandwidth_mbps": 30,
    "manual": Json::string(lh.manual()),
    "cursor": "4",
  })
  let wrong_id : Json = {
    "InstanceTrafficPackageSet": [
      { "InstanceId": "lhins-other", "TrafficPackageSet": [{}] },
    ],
  }
  let empty_rows : Json = {
    "InstanceTrafficPackageSet": [
      { "InstanceId": "lhins-test", "TrafficPackageSet": [] },
    ],
  }
  for bad in [wrong_id, empty_rows, Json::object({})] {
    assert_eq(lh.capacity({}, bad, "5"), {
      "relay_host": "capacity",
      "provider": "lighthouse",
      "traffic": "unknown",
      "expires": "unknown",
      "renewal": "unknown",
      "bandwidth_mbps": "unknown",
      "manual": Json::string(lh.manual()),
      "cursor": "5",
    })
  }
}
