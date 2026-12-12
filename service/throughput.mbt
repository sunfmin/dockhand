///|
/// Reserve traffic under the review lock before contacting the peer.
/// Even a process killed just after sending cannot spend the key twice.
/// Retain only the reservation and outcome beyond sample retention.
async fn throughput(
  store : @db.Store,
  caller : @core.Caller,
  node : String,
  key : String,
  confirm : String?,
  dry_run : Bool,
) -> @core.Answer {
  let request = @core.Request::Throughput(
    node~,
    key~,
    confirm=None,
    dry_run=false,
  )
  fn existing(tx : @db.Tx) -> (String, String)? raise {
    match
      tx.query("SELECT node,state FROM transfers WHERE request_key=?", [
        Text(key),
      ]) {
      [r] => Some((r.text(0), r.text(1)))
      _ => None
    }
  }
  let effect : Map[String, Json] = {
    "key": Json::string(key),
    "node": Json::string(node),
    "max_bytes": ToJson::to_json(@core.TRANSFER_BYTES),
    "changed": true,
    "undo": Json::null(),
    "irreversible": "The network budget is spent even if the upload fails.",
  }
  let mut reserved = false
  let answer = reviewed(
    store,
    caller,
    request,
    confirm,
    "dockhand network throughput \{node} --key \{key}",
    _ => Json::object(effect).stringify(),
    tx => {
      if existing(tx) is Some((previous, state)) {
        if previous != node {
          return @core.Answer::usage("Use a different --key for another peer.")
        }
        let result : Json = {
          "changed": false,
          "state": Json::string(state),
          "key": Json::string(key),
          "node": Json::string(node),
        }
        record(tx, caller, request, result)
        return report(result)
      }
      let now = @jobs.clock(tx)
      if tx.query(
          "SELECT at_ms+3600000 FROM transfers ORDER BY at_ms DESC LIMIT 1",
          [],
        )
        is [last] &&
        last.int64(0) > now {
        return @core.Answer::usage(
          "Throughput budget spent. Retry at Unix ms \{last.int64(0)}.",
        )
      }
      tx.execute("INSERT INTO transfers VALUES(?,?,?,'reserved')", [
        Text(key),
        Text(node),
        Int64(now),
      ])
      guard existing(tx) == Some((node, "reserved")) else {
        fail("transfer reservation failed")
      }
      reserved = !dry_run
      let result = Json::object(effect)
      tx.change(kind="throughput", id=key, from=None, to=Some(result))
      record(tx, caller, request, result)
      report(result)
    },
    dry_run~,
    direct=store.read(existing) is Some(_),
  )
  guard reserved else { return answer }
  let result = match tailscale_status() {
    Err(reason) => Err(reason)
    Ok(stdout) => {
      let view = @discovery.status(
        source="system",
        at_ms=0L,
        exit_code=0,
        stdout~,
        stderr="",
      )
      match @network.destinations(view).get(node) {
        Some(ip) =>
          inspect_local("iperf3", [
            "-c",
            ip,
            "-n",
            @core.TRANSFER_BYTES.to_string(),
            "-J",
          ])
        None => Err("not_online")
      }
    }
  }
  let r = @network.transfer(node, result)
  store.write(dry_run=false, tx => {
    let now = @jobs.clock(tx)
    tx.execute("DELETE FROM samples WHERE at_ms<?", [Int64(now - RAW_MS)])
    save_sample(tx, "transfer/" + key, now, r)
    tx.execute("UPDATE transfers SET state=? WHERE request_key=?", [
      Text(r.state),
      Text(key),
    ])
    effect["state"] = Json::string(r.state)
    effect["bytes_per_second"] = match (r.bytes, r.seconds) {
      (Some(bytes), Some(seconds)) => Json::number(bytes / seconds)
      _ => Json::null()
    }
    tx.change(
      kind="throughput",
      id=key,
      from=Some("reserved"),
      to=Some(Json::string(r.state)),
    )
    report(Json::object(effect))
  }).0
}
