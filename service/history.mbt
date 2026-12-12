///|
const RAW_MS : Int64 = 2592000000L

///|
/// Summaries cover the full window even when the bounded detail page
/// fills up. Both windows and the change cursor share one snapshot.
fn measurements(tx : @db.Tx, q : @core.History) -> @core.Answer raise {
  let table = match q.view {
    "raw" => "samples"
    "hourly" => "hourly"
    _ => "network_events"
  }
  let earliest = if q.view == "raw" { @jobs.clock(tx) - RAW_MS } else { 0L }
  fn window(start : Int64) -> Map[String, Json] raise {
    let stop = start + (q.to_ms - q.from_ms)
    let sql = " FROM \{table} WHERE at_ms>=?1 AND at_ms<?2 AND (?3='all' OR node=?3) AND (?4='all' OR path=?4)"
    fn select_json(columns : String, suffix : String) -> Array[Json] raise {
      tx
      .query("SELECT " + columns + sql + suffix, [
        Int64(start.max(earliest)),
        Int64(stop),
        Text(q.node),
        Text(q.path),
      ])
      .map(row => {
        let fields : Map[String, Json] = Map([])
        for i, key in row.columns {
          fields[key] = @json.parse(
            if key == "detail" {
              row.text(i)
            } else {
              row.values[i].json_text()
            },
          )
        }
        Json::object(fields)
      })
    }
    let aggregate = if q.view == "events" {
      "count(*) AS events"
    } else {
      (
        #|coalesce(sum(samples),0) AS samples,coalesce(sum(sent),0) AS sent,
        #|coalesce(sum(lost),0) AS lost,1.0*sum(lost)/sum(sent) AS loss,
        #|sum(rtt_ms)/sum(sent-lost) AS mean_ms,sum(bytes)/sum(seconds) AS bytes_per_second
      )
    }
    let aggregate = if q.view == "hourly" {
      aggregate + ",coalesce(sum(events),0) AS events"
    } else {
      aggregate
    }
    let rows = select_json("*", " ORDER BY at_ms DESC,rowid DESC LIMIT 501")
    let truncated = rows.length() > 500
    if truncated {
      rows.pop() |> ignore
    }
    {
      "from_ms": Json::number(start.to_double()),
      "to_ms": Json::number(stop.to_double()),
      "summary": select_json(aggregate, "")[0],
      "rows": Json::array(rows),
      "truncated": Json::boolean(truncated),
    }
  }
  let fields = window(q.from_ms)
  if q.compare_ms is Some(c) {
    fields["comparison"] = Json::object(window(c))
  }
  fields["cursor"] = Json::string(tx.cursor())
  fields["view"] = Json::string(q.view)
  report(Json::object(fields))
}

///|
/// Capture the start time after claiming the job. A late runner samples
/// now, regardless of how many deadlines passed while it was offline.
priv struct Patrol {
  at : Int64
  rows : Array[@network.Measurement]
  next_probe : Int64
  rotation : Int32
}

///|
async fn patrol(store : @db.Store) -> Patrol {
  let (at, due, rotation) = store.read(tx => {
    let row = tx.query(
        "SELECT probe_due,rotation FROM schedule WHERE object='network'",
        [],
      )[0]
    (@jobs.clock(tx), row.int64(0), row.int(1))
  })
  let (host, view) = collect_host("", "a", None)
  let rows = @network.snapshot(host, view)
  if at < due {
    return { at, rows, next_probe: due, rotation, }
  }
  let targets = @network.destinations(view)
  let nodes = targets.keys().collect()
  nodes.sort()
  let mut next = rotation
  for _ in 0..<nodes.length().min(4) {
    let node = nodes[next % nodes.length()]
    next = (next + 1) % nodes.length()
    let ping = inspect_local("tailscale", [
      "ping",
      "--c=1",
      "--until-direct=false",
      "--timeout=1s",
      targets[node],
    ])
    rows.push(@network.probe(node, ping))
  }
  { at, rows, next_probe: at + 300000L, rotation: next, }
}

///|
/// The insert and its rollups share the job checkpoint transaction.
/// The source key identifies a real observation, including a repair
/// sampled within the same minute.
fn save_sample(
  tx : @db.Tx,
  source : String,
  at : Int64,
  r : @network.Measurement,
) -> Unit raise {
  tx.execute(
    (
      #|INSERT INTO samples(at_ms,node,metric,path,state,sent,lost,rtt_ms,bytes,seconds,detail,source)
      #|VALUES(?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(source,node,metric) DO NOTHING
    ),
    [
      Int64(at),
      Text(r.node),
      Text(r.metric),
      Text(r.path),
      Text(r.state),
      Int(if r.rtt_ms is Some(_) || r.state == "lost" { 1 } else { 0 }),
      Int(if r.state == "lost" { 1 } else { 0 }),
      match r.rtt_ms {
        Some(n) => Double(n)
        None => Null
      },
      match r.bytes {
        Some(n) => Int64(n.to_int64())
        None => Null
      },
      match r.seconds {
        Some(n) => Double(n)
        None => Null
      },
      Text(r.detail),
      Text(source),
    ],
  )
}

///|
fn save_patrol(tx : @db.Tx, id : String, b : Patrol) -> Unit raise {
  for row in b.rows {
    save_sample(tx, "job/" + id, b.at, row)
  }
  tx.execute("DELETE FROM samples WHERE at_ms<?", [Int64(b.at - RAW_MS)])
  tx.execute(
    "UPDATE schedule SET probe_due=?,rotation=? WHERE object='network'",
    [Int64(b.next_probe), Int(b.rotation)],
  )
}
