///|
/// tccli configuration files outrank environment credentials. Use a fresh
/// HOME and a closed environment, even when the caller has a default profile.
async fn lighthouse(
  site : @core.RelaySite,
  action : String,
  extra : Array[String],
) -> Json {
  guard site.provider == "lighthouse" else { return Json::null() }
  try {
    guard @json.parse(checked("optokens", ["get", "tencentcloud", "--json"]))
      is {
        "fields": {
          "TENCENTCLOUD_SECRET_ID": String(id),
          "TENCENTCLOUD_SECRET_KEY": String(key),
          ..
        },
        ..
      } &&
      id != "" &&
      key != "" else {
      return Json::null()
    }
    let home = @fs.tmpdir(prefix="dockhand-cloud-")
    defer @fs.remove(home, recursive=true)
    let target = if action
      is ("DescribeInstances" | "DescribeInstancesTrafficPackages") {
      ["--InstanceIds", ToJson::to_json([site.instance]).stringify()]
    } else {
      ["--InstanceId", site.instance]
    }
    let result = @async.with_timeout(READ_MS, () => {
      @process.run(
        "tccli",
        ["lighthouse", action, "--region", site.region, ..target, ..extra],
        inherit_env=false,
        extra_env={
          "PATH": @env.get_env_var("PATH").unwrap_or(""),
          "HOME": home,
          "TENCENTCLOUD_SECRET_ID": id,
          "TENCENTCLOUD_SECRET_KEY": key,
        },
        stdin=Empty,
        stdout=Collect,
        stderr=Discard,
        cancel_handler=@process.hard_cancel(),
      )
    })
    guard result.exit_code == 0 else { return Json::null() }
    @json.parse(result.stdout_text(), reject_duplicate_keys=true)
  } catch {
    _ => Json::null()
  }
}

///|
async fn instance(site : @core.RelaySite) -> Json {
  guard lighthouse(site, "DescribeInstances", [])
    is { "InstanceSet": [item], .. } &&
    item is { "InstanceId": String(id), "PublicAddresses": Array(ips), .. } &&
    id == site.instance &&
    ips.contains(Json::string(site.public_ip)) else {
    return Json::null()
  }
  item
}

///|
async fn capacity(site : @core.RelaySite, cursor : String) -> @core.Answer {
  let info = instance(site)
  let traffic = if info is Null {
    Json::null()
  } else {
    lighthouse(site, "DescribeInstancesTrafficPackages", [])
  }
  report(site.capacity(info, traffic, cursor))
}

///|
async fn policy(site : @core.RelaySite, h : @core.HostOp) -> (String, Int32) {
  h.firewall(lighthouse(site, "DescribeFirewallRules", ["--Limit", "100"]))
}

///|
async fn firewall(
  store : @db.Store,
  caller : @core.Caller,
  h : @core.HostOp,
  site : @core.RelaySite,
  r : @core.Route,
  revision : Int64,
) -> @core.Answer {
  let rule : Json = {
    "Protocol": "UDP",
    "Port": Json::string(h.port),
    "CidrBlock": Json::string(h.source),
    "Action": "ACCEPT",
  }
  let (status, version) = if site.provider != "lighthouse" {
    ("unknown", 0)
  } else if h.dry_run {
    ("unchecked", 0)
  } else {
    let info = instance(site)
    if info is Null {
      ("unknown", 0)
    } else {
      guard r.listen() == site.public_ip ||
        (
          info is { "PrivateAddresses": Array(ips), .. } &&
          ips.contains(Json::string(r.listen()))
        ) else {
        return host_error("The cloud address does not match the listener.")
      }
      policy(site, h)
    }
  }
  if status == "conflict" {
    return host_error(
      "Firewall conflict. Preserve existing source restrictions and denies.",
    )
  }
  let changed = status is ("missing" | "unchecked")
  let fields : Map[String, Json] = {
    "relay_host": "firewall",
    "status": Json::string(status),
    "changed": Json::boolean(changed),
    "instance": Json::string(site.instance),
    "region": Json::string(site.region),
    "public": Json::string(site.public_ip),
    "rule": rule,
    "revision": ToJson::to_json(revision),
    "firewall_version": ToJson::to_json(version),
  }
  if status == "unknown" {
    fields["manual"] = Json::string(site.manual())
  }
  if changed {
    fields["undo"] = Json::null()
    fields["irreversible"] = "Exposure cannot be undone. Rule removal needs separate owner authorization."
  }
  let effect = Json::object(fields)
  let request = @core.Request::RelayHost({ ..h, confirm: None, dry_run: false, })
  let answer = reviewed(
    store,
    caller,
    request,
    h.confirm,
    "dockhand relay-host firewall \{h.port} --source \{h.source}",
    tx => {
      if relays(tx).revision == revision {
        effect.stringify()
      } else {
        "changed"
      }
    },
    tx => {
      if relays(tx).revision != revision {
        return host_error("Listener changed.")
      }
      record(tx, caller, request, {
        "object": Json::string(h.port),
        "verification": Json::string(status),
      })
      report(effect)
    },
    dry_run=h.dry_run,
    direct=!changed,
  )
  if h.confirm is None || !changed || !(answer is Report(..)) {
    return answer
  }
  // A timeout can mean success. Never repeat or remove a rule on error.
  lighthouse(site, "CreateFirewallRules", [
    "--FirewallVersion",
    version.to_string(),
    "--FirewallRules",
    Json::array([rule]).stringify(),
  ])
  |> ignore
  let (observed, now) = policy(site, h)
  let verified = observed == "present" && now == version + 1
  fields["status"] = if verified { "verified" } else { "unverified" }
  store.write(dry_run=false, tx => {
    record(tx, caller, request, Json::object(fields))
  })
  |> ignore
  if verified {
    report(Json::object(fields))
  } else {
    host_error("Cloud result unverified. Reread rules before any retry.")
  }
}
