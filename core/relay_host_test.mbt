///|
let empty_site : @core.RelaySite = {
  provider: "",
  instance: "",
  region: "",
  public_ip: "",
  peer: "",
}

///|
test "firewall range, source and snapshot validation fail closed" {
  let op : @core.HostOp = {
    verb: "firewall",
    port: "41000",
    source: "11.0.0.3/32",
    site: empty_site,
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
let vmiss : @core.RelaySite = {
  provider: "vmiss",
  public_ip: "11.0.0.1",
  peer: "personal",
  instance: "",
  region: "",
}

///|
let lighthouse : @core.RelaySite = {
  ..vmiss,
  provider: "lighthouse",
  region: "ap-test",
  instance: "lhins-test",
}

///|
test "relay host init restricts site fields by provider and separates review from confirmation" {
  let init : @core.HostOp = {
    verb: "init",
    site: lighthouse,
    port: "",
    source: "",
    evidence: None,
    dry_run: false,
    confirm: Some("plan-1"),
  }
  let manual = { ..vmiss, provider: "manual", }
  for site in [lighthouse, vmiss, manual] {
    assert_eq(@core.validate(RelayHost({ ..init, site, })), None)
  }
  fn refused(op : @core.HostOp) -> Unit raise {
    let req = @core.Request::RelayHost(op)
    assert_true(
      @core.validate(req) is Some(Refused(faults=[{ code: Usage, .. }], ..)),
      msg=ToJson::to_json(req).stringify(),
    )
  }
  refused({ ..init, confirm: Some("bad/id"), })
  refused({ ..init, dry_run: true, })
  refused({ ..init, port: "41000", })
  refused({ ..init, source: "11.0.0.3/32", })
  refused({ ..init, evidence: Some("{}"), })
  for
    site in [
      { ..vmiss, public_ip: "10.0.0.1", },
      { ..vmiss, peer: "", },
      { ..vmiss, provider: "unknown", },
      { ..vmiss, region: lighthouse.region, },
      { ..manual, instance: lighthouse.instance, },
      { ..lighthouse, instance: "other-test", },
      { ..lighthouse, instance: "lhins-", },
      { ..lighthouse, instance: "lhins-TEST", },
      { ..lighthouse, region: "", },
      { ..lighthouse, region: "-test", },
      { ..lighthouse, region: "ap_test", },
    ] {
    refused({ ..init, site, })
  }
  let check = { ..init, verb: "check", site: empty_site, confirm: None, }
  assert_eq(@core.validate(RelayHost(check)), None)
  for
    site in [
      { ..empty_site, peer: lighthouse.peer, },
      { ..empty_site, provider: lighthouse.provider, },
      { ..empty_site, public_ip: lighthouse.public_ip, },
      { ..empty_site, instance: lighthouse.instance, },
      { ..empty_site, region: lighthouse.region, },
    ] {
    refused({ ..check, site, })
  }
}

///|
test "relay site manual and capacity project safe readings and fail closed on bad shapes" {
  let other : @core.RelaySite = { ..vmiss, provider: "manual", }
  assert_true(
    lighthouse
    .manual()
    .contains("Open Lighthouse in ap-test and select lhins-test."),
  )
  assert_true(vmiss.manual().contains("app.vmiss.com"))
  assert_true(
    other
    .manual()
    .contains("Open the provider console and select this instance."),
  )
  for site in [lighthouse, vmiss, other] {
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
  assert_eq(lighthouse.capacity(info, traffic, "4"), {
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
    "manual": Json::string(lighthouse.manual()),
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
    assert_eq(lighthouse.capacity({}, bad, "5"), {
      "relay_host": "capacity",
      "provider": "lighthouse",
      "traffic": "unknown",
      "expires": "unknown",
      "renewal": "unknown",
      "bandwidth_mbps": "unknown",
      "manual": Json::string(lighthouse.manual()),
      "cursor": "5",
    })
  }
}

///|
test "relay site init_line and personal Tailscale identity enforce security bounds" {
  assert_eq(
    vmiss.init_line(),
    "dockhand relay-host init --provider vmiss --public 11.0.0.1 --peer personal",
  )
  assert_eq(
    lighthouse.init_line(),
    "dockhand relay-host init --provider lighthouse --public 11.0.0.1 --peer personal --region ap-test --instance lhins-test",
  )
  let clean_prefs : Json = {
    "RouteAll": false,
    "CorpDNS": false,
    "RunSSH": false,
    "AdvertiseRoutes": Json::null(),
    "AdvertiseTags": [],
    "ExitNodeID": "",
    "ExitNodeIP": "",
  }
  let clean_status : Json = {
    "BackendState": "Running",
    "Self": {
      "ID": "here",
      "UserID": 17,
      "Online": true,
      "Tags": Json::null(),
      "AltSharerUserID": 0,
    },
    "Peer": {
      "k1": { "ID": "personal", "UserID": 17, "Tags": [] },
      "k2": { "ID": "other", "UserID": 99 },
    },
  }
  assert_eq(vmiss.identity(clean_status, clean_prefs), "verified")
  assert_eq(
    vmiss.identity(clean_status, {
      "RouteAll": false,
      "CorpDNS": false,
      "RunSSH": false,
      "AdvertiseRoutes": [],
      "AdvertiseTags": Json::null(),
      "ExitNodeID": "",
      "ExitNodeIP": "",
      "AutoExitNode": "",
    }),
    "verified",
  )
  assert_eq(
    vmiss.identity({ "BackendState": "NeedsLogin" }, clean_prefs),
    "login_required",
  )
  assert_eq(
    vmiss.identity({ "BackendState": "NoState" }, clean_prefs),
    "login_required",
  )
  assert_eq(
    vmiss.identity({ "BackendState": "NeedsMachineAuth" }, clean_prefs),
    "approval_required",
  )
  let bad_statuses : Array[Json] = [
    { "BackendState": "Stopped" },
    {
      "BackendState": "Running",
      "Self": { "ID": "", "UserID": 17, "Online": true },
      "Peer": { "k1": { "ID": "personal", "UserID": 17 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "personal", "UserID": 17, "Online": true },
      "Peer": { "k1": { "ID": "personal", "UserID": 17 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 0, "Online": true },
      "Peer": { "k1": { "ID": "personal", "UserID": 0 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 1.5, "Online": true },
      "Peer": { "k1": { "ID": "personal", "UserID": 1.5 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 17, "Online": false },
      "Peer": { "k1": { "ID": "personal", "UserID": 17 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 17, "Online": true, "Tags": ["tag:a"] },
      "Peer": { "k1": { "ID": "personal", "UserID": 17 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 17, "Online": true },
      "Peer": { "k1": { "ID": "personal", "UserID": 17, "AltSharerUserID": 5 } },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 17, "Online": true },
      "Peer": {
        "k1": { "ID": "personal", "UserID": 17 },
        "k2": { "ID": "personal", "UserID": 17 },
      },
    },
    {
      "BackendState": "Running",
      "Self": { "ID": "here", "UserID": 17, "Online": true },
      "Peer": { "k1": { "ID": "personal", "UserID": 18 } },
    },
  ]
  for status in bad_statuses {
    assert_eq(vmiss.identity(status, clean_prefs), "unverified")
  }
  let bad_prefs : Array[Json] = [
    {
      "RouteAll": true,
      "CorpDNS": false,
      "RunSSH": false,
      "AdvertiseRoutes": [],
      "AdvertiseTags": [],
      "ExitNodeID": "",
      "ExitNodeIP": "",
    },
    {
      "RouteAll": false,
      "CorpDNS": false,
      "RunSSH": false,
      "AdvertiseRoutes": ["10.0.0.0/24"],
      "AdvertiseTags": [],
      "ExitNodeID": "",
      "ExitNodeIP": "",
    },
    {
      "RouteAll": false,
      "CorpDNS": false,
      "RunSSH": false,
      "AdvertiseRoutes": [],
      "AdvertiseTags": [],
      "ExitNodeID": "",
      "ExitNodeIP": "",
      "AutoExitNode": "any",
    },
  ]
  for prefs in bad_prefs {
    assert_eq(vmiss.identity(clean_status, prefs), "review_preferences")
  }
}
