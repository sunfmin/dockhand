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

///|
test "relay site init_line and personal Tailscale identity enforce security bounds" {
  let vmiss : @core.RelaySite = {
    provider: "vmiss",
    public_ip: "11.0.0.1",
    peer: "personal",
    instance: "",
    region: "",
  }
  let lh : @core.RelaySite = {
    ..vmiss,
    provider: "lighthouse",
    region: "ap-test",
    instance: "lhins-test",
  }
  assert_eq(
    vmiss.init_line(),
    "dockhand relay-host init --provider vmiss --public 11.0.0.1 --peer personal",
  )
  assert_eq(
    lh.init_line(),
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

///|
test "relay host verbs accept only their own site, listener and review options" {
  let none : @core.RelaySite = {
    provider: "",
    instance: "",
    region: "",
    public_ip: "",
    peer: "",
  }
  let op : @core.HostOp = {
    verb: "check",
    site: none,
    port: "",
    source: "",
    evidence: None,
    confirm: None,
    dry_run: false,
  }
  let manual = {
    ..none,
    provider: "manual",
    public_ip: "11.0.0.1",
    peer: "personal",
  }
  let cloud = {
    ..manual,
    provider: "lighthouse",
    instance: "lhins-a1",
    region: "ap-tokyo",
  }
  let init = { ..op, verb: "init", site: manual, }
  let replace = {
    ..op,
    verb: "replace",
    port: "41000",
    evidence: Some("trial"),
  }
  let retire = { ..op, verb: "retire", }
  for
    good in [
      op,
      { ..op, verb: "capacity", },
      init,
      { ..init, site: { ..manual, provider: "vmiss", }, },
      { ..init, site: cloud, confirm: Some("p1"), },
      replace,
      retire,
      { ..retire, dry_run: true, },
      { ..retire, confirm: Some("p1"), },
    ] {
    assert_eq(@core.validate(RelayHost(good)), None)
  }
  for
    bad in [
      // Review options
      { ..retire, confirm: Some("p1"), dry_run: true, },
      { ..retire, confirm: Some("bad id"), },
      { ..op, dry_run: true, },
      { ..op, verb: "capacity", confirm: Some("p1"), },
      { ..replace, dry_run: true, },
      // Onboarding
      { ..init, port: "41000", },
      { ..init, source: "0.0.0.0/0", },
      { ..init, evidence: Some("trial"), },
      { ..init, site: { ..manual, public_ip: "10.0.0.1", }, },
      { ..init, site: { ..manual, peer: "bad peer", }, },
      { ..init, site: { ..manual, provider: "other", }, },
      { ..init, site: { ..manual, instance: "lhins-a1", }, },
      { ..init, site: { ..manual, region: "ap-tokyo", }, },
      { ..init, site: { ..cloud, instance: "lhins-", }, },
      { ..init, site: { ..cloud, instance: "other-a1", }, },
      { ..init, site: { ..cloud, instance: "lhins-A1", }, },
      { ..init, site: { ..cloud, region: "", }, },
      { ..init, site: { ..cloud, region: "ap_tokyo", }, },
      // A site belongs to init alone
      { ..op, site: { ..none, provider: "manual", }, },
      { ..op, site: { ..none, public_ip: "11.0.0.1", }, },
      { ..op, site: { ..none, peer: "personal", }, },
      { ..op, site: { ..none, region: "ap-tokyo", }, },
      // Listener, source and evidence
      { ..op, port: "41000", },
      { ..op, source: "0.0.0.0/0", },
      { ..op, evidence: Some("trial"), },
      { ..replace, port: "1023", },
      { ..replace, evidence: None, },
      { ..op, verb: "other", },
    ] {
    assert_true(@core.validate(RelayHost(bad)) is Some(_), msg="\{bad.verb}")
  }
}
