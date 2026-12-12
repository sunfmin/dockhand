///|
/// One stable Tailscale identity. Names, IPs and public keys can change.
#derive(Eq, Hash, Debug)
pub(all) struct NodeKey {
  tailnet : String
  id : String
}

///|
/// Online is the daemon's report. Reachability needs a separate probe.
#derive(Eq, Debug)
pub(all) enum Presence {
  Unknown
  Offline
  Online
}

///|
/// Visible covers the observer and its permitted peers in this tailnet.
#derive(Eq, Debug)
pub(all) enum Scope {
  Visible(String)
  LoggedOut
  Denied
  Unavailable
  Invalid
}

///|
/// The source is a caller-assigned identifier for one authorized observer.
/// Times are Unix milliseconds, including for failed attempts.
#derive(Eq, Debug)
pub(all) struct Observation {
  source : String
  at_ms : Int64
  scope : Scope
}

///|
/// A node as seen by one observer. Addresses are candidate destinations.
/// Status supplies no evidence of the route taken by a packet.
#derive(Eq, Debug)
pub struct Sighting {
  key : NodeKey
  is_self : Bool
  name : String?
  presence : Presence
  addresses : FixedArray[String]
}

///|
/// A failed observation carries its reason and no sightings.
#derive(Eq, Debug)
pub struct View {
  observation : Observation
  sightings : FixedArray[Sighting]
}

///|
/// Interpret one completion of tailscale status --json. Discard diagnostics,
/// account details and all fields unrelated to identity and visibility.
pub fn status(
  source~ : String,
  at_ms~ : Int64,
  exit_code~ : Int32,
  stdout~ : String,
  stderr~ : String,
) -> View {
  fn failed(scope) {
    View::{ observation: { source, at_ms, scope, }, sightings: [], }
  }
  if exit_code != 0 {
    let err = stderr.to_lower()
    return View::unavailable(
      source~,
      at_ms~,
      denied=err.contains("access denied") || err.contains("permission denied"),
    )
  }
  let json = @json.parse(stdout) catch { _ => return failed(Invalid) }
  match json {
    { "BackendState": "NeedsLogin", .. } => return failed(LoggedOut)
    { "BackendState": "Running", .. } => ()
    { "BackendState": String(_), .. } => return failed(Unavailable)
    _ => return failed(Invalid)
  }
  guard json
    is {
      "CurrentTailnet": { "StableID": String(tailnet), .. },
      "Self": here,
      ..
    } &&
    !tailnet.trim().is_empty() else {
    return failed(Invalid)
  }
  guard sighting(tailnet, here, true) is Some(observer) else {
    return failed(Invalid)
  }
  let rows = [observer]
  let seen = Set::from_array([observer.key.id])
  match json {
    { "Peer": Object(peers), .. } =>
      for _, peer in peers {
        guard sighting(tailnet, peer, false) is Some(row) &&
          !seen.contains(row.key.id) else {
          return failed(Invalid)
        }
        seen.insert(row.key.id)
        rows.push(row)
      }
    { "Peer": Null, .. } => ()
    { "Peer": _, .. } => return failed(Invalid)
    _ => ()
  }
  {
    observation: { source, at_ms, scope: Visible(tailnet), },
    sightings: FixedArray::from_array(rows),
  }
}

///|
/// Peer map keys rotate. Require the stable ID inside the record.
fn sighting(tailnet : String, row : Json, is_self : Bool) -> Sighting? {
  guard row is { "ID": String(id), .. } && !id.trim().is_empty() else {
    return None
  }
  let addresses = []
  match row {
    { "TailscaleIPs": Array(ips), .. } =>
      for ip in ips {
        guard ip is String(address) && !address.is_empty() else { return None }
        addresses.push(address)
      }
    { "TailscaleIPs": Null, .. } => ()
    { "TailscaleIPs": _, .. } => return None
    _ => ()
  }
  let name = match row {
    { "HostName": String(s), .. } => Some(s)
    _ => None
  }
  let presence = match row {
    { "Online": True, .. } => Online
    { "Online": False, .. } => Offline
    _ => Unknown
  }
  Some({
    key: { tailnet, id, },
    is_self,
    name,
    presence,
    addresses: FixedArray::from_array(addresses),
  })
}

///|
/// An observer that could not run supplies no sightings.
pub fn View::unavailable(
  source~ : String,
  at_ms~ : Int64,
  denied~ : Bool,
) -> View {
  {
    observation: { source, at_ms, scope: failure_scope(denied), },
    sightings: [],
  }
}

///|
/// Keep a known denial distinct from a daemon or launch failure.
fn failure_scope(
  denied : Bool,
) -> Scope where {
  proof_ensure: result => {
    match result {
      Denied => denied
      Unavailable => !denied
      _ => false
    }
  },
} {
  if denied {
    Denied
  } else {
    Unavailable
  }
}
