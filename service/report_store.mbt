///|
/// The detail column and node identifiers stay in the history command.
/// Include events for the same half-open interval as the raw samples.
fn recent(tx : @db.Tx) -> Json raise {
  let end = @jobs.clock(tx)
  let start = end - @core.QUALITY_MS.to_int64()
  let row = tx.query(
      (
        #|SELECT max(at_ms),count(*),sum(sent),sum(lost),
        #| (SELECT count(*) FROM network_events WHERE at_ms>=?1 AND at_ms<?2)
        #| FROM samples WHERE at_ms>=?1 AND at_ms<?2
      ),
      [Int64(start), Int64(end)],
    )[0]
  if row.is_null(0) {
    return gap(
      "no_recent_samples", "Check network patrol in dockhand service status.",
    )
  }
  {
    "from_ms": Json::number(start.to_double()),
    "to_ms": Json::number(end.to_double()),
    "last_ms": Json::number(row.int64(0).to_double()),
    "samples": ToJson::to_json(row.int(1)),
    "sent": ToJson::to_json(row.int(2)),
    "lost": ToJson::to_json(row.int(3)),
    "events": ToJson::to_json(row.int(4)),
  }
}

///|
/// Last installation receipts are evidence of an attempt, not a fresh probe.
/// Leave proxy, login, account names, keys and installer diagnostics out.
fn accounts_summary(tx : @db.Tx, owner : Bool) -> Json raise {
  if !owner {
    let row = tx.query(
        "SELECT count(*),count(*) FILTER(WHERE state='active') FROM accounts",
        [],
      )[0]
    return {
      "count": ToJson::to_json(row.int(0)),
      "active": ToJson::to_json(row.int(1)),
    }
  }
  let rows : Array[Json] = []
  for row in tx.query("SELECT name FROM accounts ORDER BY base", []) {
    let name = row.text(0)
    guard reservation(tx, name) is Some(r) else { fail("invalid reservation") }
    let dev = development(tx, name)
    let tools : Json = match dev.result {
      Null =>
        gap(
          if dev.revision == 0L {
            "no_attempt"
          } else {
            "pending"
          },
          "Check dockhand dev inspect for this account.",
        )
      { "state": "runner_failed", .. } => { "state": "runner_failed" }
      data => @core.tool_receipt(data)
    }
    rows.push({
      "uid": ToJson::to_json(r.uid()),
      "state": Json::string(r.state),
      "pending": Json::boolean(r.pending != ""),
      "tools": tools,
    })
  }
  Json::array(rows)
}

///|
fn recovery(tx : @db.Tx) -> Json raise {
  let leases : Map[String, Json] = Map([])
  for node in ["tailscale", "rex"] {
    let l = lease(tx, node)
    if l.port < 0 {
      continue
    }
    let last : Json = match l.last {
      { "at": Number(at, ..), "live": { "result": String(result), .. }, .. } =>
        {
          "at_ms": Json::number(at),
          "verified": Json::boolean(result == "verified"),
        }
      _ => gap("unobserved", "Check dockhand mapping inspect " + node + ".")
    }
    leases[node] = {
      "failures": ToJson::to_json(l.failures),
      "due": Json::number(l.due.to_double()),
      "last": last,
    }
  }
  let daemon = installed(tx)
  {
    "desired": Json::string(daemon.desired),
    "pending": Json::boolean(daemon.pending != ""),
    "checks": Json::array(checks(tx)),
    "leases": Json::object(leases),
  }
}

///|
/// Release the SQLite snapshot before checking the live relay. No provider
/// API, secret profile or remote traffic test is needed for this view.
async fn relay_summary(state : Relays) -> Json {
  let fields : Map[String, Json] = {
    "pending": Json::boolean(state.pending != ""),
    "configured": Json::boolean(state.site is Some(_)),
    "listeners": ToJson::to_json(state.entries.length()),
  }
  if state.site is Some(site) {
    guard host_check(state, site, "")
      is {
        "identity": identity,
        "udp": Array(udp),
        "missing": missing,
        "next": next,
        ..
      } else {
      fail("invalid host check")
    }
    fields["identity"] = identity
    fields["verified_udp"] = ToJson::to_json(udp.length())
    fields["missing"] = missing
    fields["next"] = next
  } else if state.entries.any(r => r.id != "derp") {
    fields["verified_udp"] = gap(
      "no_site", "Check dockhand relay ls and relay-host --help.",
    )
  }
  if state.entries.iter().find_first(r => r.id == "derp") is Some(derp) {
    fields["derp"] = if serving_derp(derp) {
      "tls_and_stun"
    } else {
      gap("unverified", "Check dockhand relay inspect derp.")
    }
  }
  Json::object(fields)
}

///|
async fn stored(fields : Map[String, Json], db : String, owner : Bool) -> Unit {
  let fix = "Check --db and dockhand db export --help."
  fn missing(reason) {
    let absent = gap(reason, fix)
    for key in ["history", "accounts", "recovery", "incidents", "relay"] {
      fields[key] = absent
    }
  }
  let store = @db.open_current(db, known=@core.migrations.length()) catch {
    Newer(..) => return missing("store_newer")
    _ => return missing("store_read")
  }
  guard store is Some(s) else { return missing("no_current_store") }
  defer s.close()
  let bad = gap("store_read", fix)
  let state = s.read(tx => {
    fields["history"] = recent(tx) catch { _ => bad }
    fields["accounts"] = accounts_summary(tx, owner) catch { _ => bad }
    fields["recovery"] = recovery(tx) catch { _ => bad }
    fields["incidents"] = Json::array(incidents(tx, None)) catch { _ => bad }
    Some(relays(tx)) catch {
      _ => None
    }
  }) catch {
    _ => return missing("store_read")
  }
  if fields["recovery"] is Object(data) && data.contains("checks") {
    data["state"] = Json::string(manager(db).state()) catch {
      _ => gap("unavailable", "Check dockhand service status.")
    }
  }
  fields["relay"] = match state {
    Some(state) =>
      relay_summary(state) catch {
        _ => gap("unavailable", "Check dockhand relay ls.")
      }
    None => bad
  }
}
