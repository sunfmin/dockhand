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
