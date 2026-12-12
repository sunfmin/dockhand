///|
/// Both sources report resident memory and CPU in units of one core.
/// A new process can lack a CPU baseline in hostvitals.
priv struct ProcessSample {
  uid : Int32
  name : String
  cpu_percent : Double?
  resident_bytes : Double
}

///|
#derive(ToJson)
priv struct Usage {
  uid : Int32
  mut processes : Int32
  mut cpu_percent : Double
  mut unmeasured_cpu : Int32
  mut resident_bytes : Double
  agents : Map[String, Int32]
}

///|
fn words(line : StringView) -> Array[StringView] {
  line.split(" ").filter(s => s != "").collect()
}

///|
fn measurement(text : StringView) -> Double raise {
  let n = @string.parse_double(text)
  guard n >= 0 && n <= 9007199254740991.0 else { fail("invalid measurement") }
  n
}

///|
/// ps comm is an executable name or path. Ignore arbitrary names, including
/// ones containing spaces. Never treat a final word as an executable.
fn process_table(text : String) -> Array[ProcessSample] raise {
  let rows = []
  for line in text.trim().split("\n") {
    guard words(line) is [id, cpu, rss, name, .. rest] else {
      fail("partial ps")
    }
    rows.push(ProcessSample::{
      uid: @string.parse_int(id),
      name: if rest.is_empty() {
        name.split("/").to_array().last().unwrap().to_owned()
      } else {
        ""
      },
      cpu_percent: Some(measurement(cpu)),
      resident_bytes: measurement(rss) * 1024,
    })
  }
  rows
}

///|
/// Only owner reports can associate usage with a UID.
pub fn process_usage(data : Json, owner : Bool) -> (Json, Json) raise {
  let rows : Array[ProcessSample] = match data {
    String(table) => process_table(table)
    Array(rows) =>
      rows.map(row => {
        guard row
          is {
            "uid": Number(id, ..),
            "name": String(name),
            "resident_bytes": Number(rss, ..),
            "cpu_percent": cpu,
            ..
          } &&
          id.to_int().to_double() == id else {
          fail("invalid process")
        }
        let cpu_percent = match cpu {
          Number(n, ..) => Some(n)
          Null => None
          _ => fail("invalid CPU")
        }
        ProcessSample::{
          uid: id.to_int(),
          name,
          cpu_percent,
          resident_bytes: rss,
        }
      })
    _ => fail("missing table")
  }
  guard !rows.is_empty() else { fail("empty ps") }
  let groups : Map[Int32, Usage] = Map([])
  let agents : Map[String, Int32] = Map([])
  for row in rows {
    guard row.resident_bytes >= 0 && row.resident_bytes <= 9007199254740991.0 else {
      fail("invalid RSS")
    }
    let id = row.uid
    if !groups.contains(id) {
      groups[id] = {
        uid: id,
        processes: 0,
        cpu_percent: 0,
        unmeasured_cpu: 0,
        resident_bytes: 0,
        agents: Map([]),
      }
    }
    let group = groups[id]
    group.processes += 1
    group.resident_bytes += row.resident_bytes
    match row.cpu_percent {
      Some(n) if n >= 0 && n <= 1000000 => group.cpu_percent += n
      None => group.unmeasured_cpu += 1
      _ => fail("invalid CPU")
    }
    if row.name is ("codex" | "claude" | "gemini" | "aider") {
      for counts in [agents, group.agents] {
        counts[row.name] = counts.get(row.name).unwrap_or(0) + 1
      }
    }
  }
  let users : Json = if owner {
    let ids = groups.keys().collect()
    ids.sort()
    ToJson::to_json(ids.map(id => groups[id]))
  } else {
    {
      "count": ToJson::to_json(groups.length()),
      "processes": ToJson::to_json(rows.length()),
    }
  }
  (users, ToJson::to_json(agents))
}

///|
/// Project each host field independently. A failed optional measurement
/// leaves the caller free to try the native fallback for just that field.
pub fn mac_vitals(data : Json) -> Map[String, Json] {
  let fields : Map[String, Json] = Map([])
  if data
    is {
      "cpu": {
        "idle_percent": Number(idle, ..),
        "logical_cores": Number(cores, ..),
        ..
      },
      "load_average": [Number(load, ..), ..],
      ..
    } &&
    idle >= 0 &&
    idle <= 100 &&
    cores > 0 &&
    cores <= 65536 &&
    load >= 0 &&
    load < 1000000 {
    fields["cpu"] = {
      "busy_percent": Json::number(100 - idle),
      "logical_cores": Json::number(cores),
      "load_1m": Json::number(load),
    }
  }
  if data
    is {
      "memory": {
        "total_bytes": Number(total, ..),
        "free_percent": Number(free, ..),
        ..
      },
      ..
    } &&
    total > 0 &&
    total <= 9007199254740991.0 &&
    free >= 0 &&
    free <= 100 {
    fields["memory"] = {
      "total_bytes": Json::number(total),
      "free_percent": Json::number(free),
    }
  }
  if data is { "memory": { "pressure": String(level), .. }, .. } &&
    level is ("normal" | "warn" | "critical") {
    fields["pressure"] = Json::string(level)
  }
  fields
}

///|
pub fn resource(field : String, raw : String, mac : Bool) -> Json raise {
  let text = raw.trim()
  match field {
    "disk" => {
      guard text.split("\n").collect() is [_, line] &&
        words(line) is [_, size, _, avail, _, "/"] else {
        fail("df")
      }
      let total = measurement(size)
      let free = measurement(avail)
      guard free <= total && total > 0 else { fail("disk size") }
      {
        "total_bytes": Json::number(total * 1024),
        "available_bytes": Json::number(free * 1024),
      }
    }
    "cpu" => {
      let load = match words(text) {
        ["{", one, _, _, "}"] if mac => one
        [one, _, _, ..] if !mac => one
        _ => fail("load average")
      }
      { "load_1m": Json::number(measurement(load)) }
    }
    "memory" if mac => { "total_bytes": Json::number(measurement(text)) }
    "memory" => {
      let mut total = 0.0
      let mut available = -1.0
      for line in text.split("\n") {
        match words(line) {
          ["MemTotal:", n, "kB"] => total = measurement(n)
          ["MemAvailable:", n, "kB"] => available = measurement(n)
          _ => ()
        }
      }
      guard total > 0 && available >= 0 && available <= total else {
        fail("meminfo")
      }
      {
        "total_bytes": Json::number(total * 1024),
        "available_bytes": Json::number(available * 1024),
      }
    }
    "pressure" if mac =>
      match text {
        "1" => "normal"
        "2" => "warn"
        "4" => "critical"
        _ => fail("pressure")
      }
    "pressure" => {
      guard words(text) is ["some", avg, ..] &&
        avg.strip_prefix("avg10=") is Some(s) &&
        measurement(s) <= 100 else {
        fail("psi")
      }
      { "some_avg10_percent": Json::number(measurement(s)) }
    }
    _ => fail("unknown resource")
  }
}

///|
/// Linux /proc/stat counts guest time in the user columns already.
/// Exclude idle and I/O wait. A reset or an empty window is not idle.
pub fn linux_busy(before : String, after : String) -> Double raise {
  fn ticks(raw : String) -> Array[Double] raise {
    guard words(raw.split("\n").next().unwrap_or(""))
      is ["cpu", user, nice, system, idle, wait, irq, soft, steal, ..] else {
      fail("cpu counters")
    }
    [user, nice, system, idle, wait, irq, soft, steal].map(measurement)
  }
  let first = ticks(before)
  let last = ticks(after)
  let mut total = 0.0
  let mut busy = 0.0
  for i, t in last {
    guard t >= first[i] else { fail("counter reset") }
    total += t - first[i]
    if i != 3 && i != 4 {
      busy += t - first[i]
    }
  }
  guard total > 0 else { fail("no cpu ticks") }
  busy * 100 / total
}
