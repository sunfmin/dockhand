///|
/// The daemon's stable IDs distinguish even identically named hosts.
fn host_id(row : @discovery.Sighting) -> String {
  row.key.tailnet + "/" + row.key.id
}

///|
#derive(Eq)
priv struct Intent {
  duties : String
  revision : Int64
}

///|
fn intents(tx : @db.Tx) -> Map[String, Intent] raise {
  let result = Map([])
  for
    row in tx.query(
      "SELECT host,duties,revision FROM management ORDER BY host",
      [],
    ) {
    result[row.text(0)] = Intent::{
      duties: row.text(1),
      revision: row.int64(2),
    }
  }
  result
}

///|
/// Join local intent to self alone. A peer has its own store.
async fn inventory(store : @db.Store, host : String?) -> @core.Answer {
  let view = @local.collect(source="system", timeout_ms=3000)
  let scope = match view.observation.scope {
    Visible(_) => "visible"
    LoggedOut => "logged_out"
    Denied => "denied"
    Invalid => "invalid"
    Unavailable => "unavailable"
  }
  let (saved, cursor) = store.read(tx => (intents(tx), tx.cursor()))
  let nodes : Array[Json] = []
  fn add(id : String, row : @discovery.Sighting?) {
    let intent = saved.get(id).unwrap_or({ duties: "", revision: 0L, })
    let peer = row is Some({ is_self: false, .. })
    let presence = match row {
      Some({ presence: Online, .. }) => "online"
      Some({ presence: Offline, .. }) => "offline"
      _ => "unknown"
    }
    if host is None || host == Some(id) {
      nodes.push({
        "host": Json::string(id),
        "self": Json::boolean(row is Some({ is_self: true, .. })),
        "name": @core.optional_json(row.bind(r => r.name)),
        "addresses": ToJson::to_json(row.map(r => r.addresses).unwrap_or([])),
        "presence": Json::string(presence),
        "managed": if peer {
          Json::null()
        } else {
          Json::boolean(intent.duties != "")
        },
        "duties": Json::string(if peer { "" } else { intent.duties }),
        "revision": Json::number(
          if peer {
            0.0
          } else {
            intent.revision.to_double()
          },
        ),
      })
    }
  }
  for row in view.sightings {
    let id = host_id(row)
    add(id, Some(row))
    saved.remove(id)
  }
  for id, state in saved {
    if state.duties != "" {
      add(id, None)
    }
  }
  if host is Some(_) && nodes.is_empty() {
    return @core.Answer::usage("Unknown host. Run dockhand ls on this machine.")
  }
  let report : Json = {
    "scope": Json::string(scope),
    "nodes": Json::array(nodes),
    "cursor": Json::string(cursor),
  }
  Report(report=report.stringify())
}
