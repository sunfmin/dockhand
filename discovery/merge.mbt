///|
/// Inclusive observation window in Unix milliseconds. A clock ahead of
/// the caller cannot make a report current.
pub fn in_window(
  at_ms : Int64,
  since_ms~ : Int64,
  now_ms~ : Int64,
) -> Bool where {
  proof_ensure: result => result == (since_ms <= at_ms && at_ms <= now_ms),
} {
  since_ms <= at_ms && at_ms <= now_ms
}

///|
/// A destination in one observer's view, with the report it came from.
#derive(Eq, Debug)
pub struct AccessPath {
  observation : Observation
  sighting : Sighting
}

///|
/// The newest report supplies the display name and presence. Each observer
/// retains its own candidate addresses, even when reports disagree.
#derive(Eq, Debug)
pub struct Node {
  key : NodeKey
  name : String?
  presence : Presence
  paths : FixedArray[AccessPath]
}

///|
/// A caller attests to a specific pair, from a local service or explicit
/// confirmation. The source identifies the evidence, free of credentials.
#derive(Eq, Debug)
pub(all) enum Evidence {
  LocalService
  Confirmed
}

///|
#derive(Eq, Debug)
pub(all) struct SameMachine {
  a : NodeKey
  b : NodeKey
  evidence : Evidence
  source : String
  at_ms : Int64
}

///|
/// The latest attempts include failures and stale views. Nodes and their
/// links cover the requested window alone. Absence means unknown.
#derive(Eq, Debug)
pub struct Snapshot {
  attempts : FixedArray[Observation]
  nodes : FixedArray[Node]
  links : FixedArray[SameMachine]
}

///|
/// Compose caller-supplied views and still-valid attestations. A newer
/// attempt replaces the whole view of that source, even on failure.
/// Equal timestamps prefer the later input. Node order is unspecified.
pub fn merge(
  views : Array[View],
  links~ : Array[SameMachine],
  since_ms~ : Int64,
  now_ms~ : Int64,
) -> Snapshot {
  let latest : Map[String, Int32] = Map([])
  for i, view in views {
    let { source, at_ms, .. } = view.observation
    if latest.get(source) is Some(j) && views[j].observation.at_ms > at_ms {
      continue
    }
    latest[source] = i
  }
  let attempts = []
  let paths : Map[NodeKey, Array[AccessPath]] = Map([])
  for i, view in views {
    let observation = view.observation
    if latest[observation.source] != i {
      continue
    }
    attempts.push(observation)
    if in_window(observation.at_ms, since_ms~, now_ms~) {
      for sighting in view.sightings {
        paths
        .get_or_init(sighting.key, () => [])
        .push({ observation, sighting, })
      }
    }
  }
  let nodes : Array[Node] = []
  for key, reports in paths {
    let mut newest = reports[0]
    for report in reports {
      if report.observation.at_ms >= newest.observation.at_ms {
        newest = report
      }
    }
    nodes.push({
      key,
      name: newest.sighting.name,
      presence: newest.sighting.presence,
      paths: FixedArray::from_array(reports),
    })
  }
  let verified = links
    .iter()
    .filter(link => {
      link.a != link.b &&
      !link.source.trim().is_empty() &&
      in_window(link.at_ms, since_ms~, now_ms~) &&
      paths.contains(link.a) &&
      paths.contains(link.b)
    })
  {
    attempts: FixedArray::from_array(attempts),
    nodes: FixedArray::from_array(nodes),
    links: FixedArray::from_iter(verified),
  }
}

///|
/// A node outside the combined visibility of fresh reports is unknown.
pub fn Snapshot::presence(self : Snapshot, key : NodeKey) -> Presence {
  for node in self.nodes {
    if node.key == key {
      return node.presence
    }
  }
  Unknown
}
