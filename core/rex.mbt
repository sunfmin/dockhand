///|
pub let rex_verbs : ReadOnlyArray[(String, String)] = [
  ("ls", "List the acting user's default local server."),
  ("inspect", "Inspect service ownership, work and embedded network readiness."),
  ("install", "Pin Rex from PATH and take over startup for this account."),
  ("restart", "Replace the observed instance once."),
  ("repair", "Recover the pinned unit or restore embedded service."),
  ("upgrade", "Activate Rex from PATH with the previous pin retained."),
]

///|
/// Unknown ownership or work is never an idle observation, even for force.
pub fn may_stop(
  verified : Bool,
  busy : Bool,
  force : Bool,
) -> Bool where {
  proof_ensure: result => result == (verified && (!busy || force)),
} {
  verified && !(busy && !force)
}

///|
pub fn rex_ids(rows : Json, count : Int32) -> FixedArray[String] raise {
  guard rows is { "sessions": Array(items), .. } && items.length() == count else {
    fail("incomplete sessions")
  }
  let ids = []
  for item in items {
    guard item is { "session_id": String(id), .. } &&
      id.strip_prefix("session:") is Some(name) &&
      identifier(name.to_owned()) &&
      !ids.contains(id) else {
      fail("invalid session")
    }
    ids.push(id)
  }
  ids.sort()
  FixedArray::from_array(ids)
}

///|
/// ps comm omits arguments. Keep descendants even if parents appear last.
pub fn rex_programs(
  table : String,
  pid : Int32,
) -> FixedArray[RexProgram] raise {
  let children : Map[Int32, Array[RexProgram]] = Map([])
  let mut found = false
  for line in table.split("\n") {
    if line.trim().is_empty() {
      continue
    }
    let words = line.trim().split(" ").filter(s => s != "").collect()
    guard words is [p, parent, ..] && words.length() >= 3 else {
      fail("partial ps")
    }
    let id = @string.parse_int(p)
    if id == pid {
      found = true
    }
    let parent = @string.parse_int(parent)
    let name = words
      .last()
      .unwrap()
      .split("/")
      .to_array()
      .last()
      .unwrap()
      .to_owned()
    if !children.contains(parent) {
      children[parent] = []
    }
    children[parent].push({
      pid: id,
      program: if identifier(name) {
        name
      } else {
        "other"
      },
    })
  }
  guard found else { fail("server exited") }
  let queue = [pid]
  let rows = []
  for i = 0; i < queue.length(); i = i + 1 {
    for child in children.get(queue[i]).unwrap_or([]) {
      guard !queue.contains(child.pid) else { fail("invalid process tree") }
      queue.push(child.pid)
      rows.push(child)
    }
  }
  FixedArray::from_array(rows)
}

///|
#derive(ToJson, FromJson, Eq)
pub struct RexProgram {
  pid : Int32
  program : String
}

///|
#derive(ToJson, FromJson, Eq)
pub(all) struct RexView {
  manager : String
  manager_pid : Int32
  pid : Int32
  endpoint_hash : String
  socket : String
  instance : String
  host : String
  version : String
  network : String
  node : String
  pairing : String
  sessions : FixedArray[String]
  connections : Int32
  programs : FixedArray[RexProgram]
}

///|
pub fn RexView::busy(self : RexView) -> Bool {
  self.connections > 0 || !self.sessions.is_empty() || !self.programs.is_empty()
}

///|
pub fn RexView::verified(self : RexView) -> Bool {
  self.socket == "verified" &&
  self.connections >= 0 &&
  self.pid == self.manager_pid
}

///|
/// Check the previous endpoint, identities and every session independently.
/// No task continuity follows from a successful replacement.
pub fn RexView::replaces(
  v : RexView,
  before : RexView,
  label : String,
  version : String,
  rollback~ : Bool = false,
) -> Bool {
  (before.endpoint_hash == "" || v.endpoint_hash == before.endpoint_hash) &&
  v.verified() &&
  v.manager == label &&
  v.version == version &&
  v.instance != before.instance &&
  v.pid != before.pid &&
  (before.host == "" || v.host == before.host) &&
  (before.node == "" || v.node == before.node) &&
  before.sessions.all(s => v.sessions.contains(s)) &&
  (
    (v.network == "running" && v.node != "" && v.pairing == "ready") ||
    (rollback && before.network == v.network) ||
    (
      before.node == "" &&
      before.network != "running" &&
      v.network == "login_required"
    )
  )
}
