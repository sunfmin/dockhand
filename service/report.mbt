///|
fn gap(reason : String, fix : String) -> Json {
  {
    "reason": Json::string(reason),
    "at_ms": Json::number(@env.now().to_double()),
    "fix": Json::string(fix),
  }
}

///|
async fn machine_report(
  caller : @core.Caller,
  db : String,
  version : String,
) -> @core.Answer {
  let owner = caller.report_details()
  let fields : Map[String, Json] = {
    "kind": "dockhand.report",
    "version": 1,
    "start_ms": Json::number(@env.now().to_double()),
    "scope": if owner {
      "owner"
    } else {
      "aggregate"
    },
  }
  let os = inspect_local("uname", ["-s"]).unwrap_or("").trim()
  let mac = os == "Darwin"
  fields["os"] = if os is ("Darwin" | "Linux") {
    Json::string(os.to_owned())
  } else {
    gap("unavailable", "Check uname -s.")
  }
  @async.with_task_group(group => {
    group.spawn_bg(() => resources(fields, os, owner))
    // Share the initial server observation. Rex checks the instance again
    // after enumerating work, so an intervening replacement stays unknown.
    let initial = group.spawn(rex_status)
    group.spawn_bg(() => {
      fields["network"] = network_summary(
        collect_host("", "a", None, initial=initial.wait()).0,
      )
    })
    group.spawn_bg(() => fields["permissions"] = permissions(mac))
    group.spawn_bg(() => fields["versions"] = versions(version, mac))
    group.spawn_bg(() => fields["rex"] = rex_summary(initial.wait()))
    group.spawn_bg(() => stored(fields, db, owner))
  })
  fields["end_ms"] = Json::number(@env.now().to_double())
  report(Json::object(fields))
}

///|
fn[T : ToJson] or_gap(
  value : T?,
  fix : String,
  reason~ : String = "unknown",
) -> Json {
  value.map_or_else(() => gap(reason, fix), v => ToJson::to_json(v))
}

///|
fn network_summary(h : @network.Host) -> Json {
  {
    "at_ms": Json::number(h.end_ms),
    "system_udp": or_gap(h.system_udp, "Check lsof -nP -iUDP."),
    "rex_udp": or_gap(h.rex_udp, "Check Rex and lsof."),
    "mappings": or_gap(h.mappings, "Check upnpc -l.", reason="incomplete"),
    "forwarding": or_gap(h.forwarding, "Check the IPv4 forwarding sysctl."),
    "tailscale": Json::string(h.tailscale),
    "rex": Json::string(h.rex),
    "findings": ToJson::to_json(@network.findings(h, check_peer=false)),
  }
}
