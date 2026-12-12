///|
async fn checked(program : String, args : Array[String]) -> String {
  let result = command(program, args)
  guard result.exit_code == 0 else { fail(program) }
  result.stdout_text().trim().to_owned()
}

///|
async fn ctl(args : Array[String]) -> Unit {
  checked("systemctl", args) |> ignore
}

///|
async fn occupied(transport : String, port : String) -> Bool {
  checked("ss", ["-Han" + transport, "sport = :" + port]) != ""
}

///|
async fn local_addresses() -> Array[String] {
  let ips = []
  for line in checked("ip", ["-o", "-4", "addr", "show"]).split("\n") {
    if line.split(" inet ").collect() is [_, addr] {
      ips.push(addr.split("/").collect()[0].to_owned())
    }
  }
  guard !ips.is_empty() else { fail("no addresses") }
  ips
}

///|
async fn ruleset() -> String {
  checked("nft", ["-n", "list", "ruleset"])
}

///|
fn normalized(text : String) -> String {
  text
  .replace(old="type 2 ", new="type local ")
  .replace(old="status 0x20 ", new="status dnat ")
  .split("\n")
  .map(l => l.trim().to_owned())
  .filter(l => l != "")
  .collect()
  .join("\n")
}

///|
fn table(rules : String, id : String) -> String {
  let prefix = "table ip dockhand_" + id + " {"
  for part in rules.split("\n}") {
    if part.trim().has_prefix(prefix) {
      return normalized(part.to_owned() + "\n}")
    }
  }
  ""
}

///|
fn other_dnat(rules : String, id : String, owned : String) -> Bool {
  let port = "udp dport " + id + " "
  rules
  .split("\n")
  .any(line => {
    line.contains(port) &&
    line.contains("dnat") &&
    !owned.contains(normalized(line.to_owned()))
  })
}

///|
priv struct Batch {
  script : String
  stale : Array[@core.Route]
}

///|
async fn nft(script : String, check : Bool) -> Unit {
  if script != "" {
    let mode = if check { "-c" } else { "" }
    checked("/bin/sh", [
      "-ec",
      "printf '%s' \"$1\" | nft " + mode + " -f -",
      "nft",
      script,
    ])
    |> ignore
  }
}

///|
/// Build one atomic batch. Compare full tables, including hooks and
/// priorities. Refuse any unrecognized contents even in our namespace.
async fn batch(
  before : Array[@core.Route],
  after : Array[@core.Route],
  rules : String,
  retry : Bool,
  reporting : Bool,
) -> Batch {
  let stale = []
  let lines = []
  let both = before + after.filter(x => !before.any(y => x.id == y.id))
  for row in both {
    let old = before.iter().find_first(x => x.id == row.id)
    let new = after.iter().find_first(x => x.id == row.id)
    let got = table(rules, row.id)
    let prev = old.map(x => x.rules()).unwrap_or("")
    let want = new.map(x => x.rules()).unwrap_or("")
    if got != "" &&
      !(got == normalized(prev) || (retry && got == normalized(want))) {
      fail("foreign rules")
    }
    if reporting && prev == want && got != normalized(prev) {
      fail("owner repair required")
    }
    if prev != want && prev != "" {
      stale.push(row)
    }
    // Traffic during withdrawal has a local, untranslated reply tuple.
    // It survives a new DNAT rule until expiry unless retired explicitly.
    if got == "" && want != "" {
      stale.push({ ..row, to: row.listen() + ":" + row.id, })
    }
    if got == normalized(want) && !(new is Some(_) && old is None) {
      continue
    }
    let name = "ip dockhand_" + row.id
    if got != "" {
      lines.push("delete table " + name)
    }
    if new is Some(_) {
      if occupied("u", row.id) || other_dnat(rules, row.id, got) {
        fail("occupied")
      }
    }
    if want != "" {
      lines.push("create table " + name)
      lines.push(want)
    }
  }
  let script = if lines.is_empty() { "" } else { lines.join("\n") + "\n" }
  nft(script, true)
  { script, stale, }
}

///|
/// Match both sides of the old translation. conntrack returns one on
/// zero matches as well as on failures, so verify the empty result.
async fn forget(row : @core.Route) -> Unit {
  guard row.to.split(":").collect() is [ip, port] else { fail("target") }
  let filter = [
    "-p",
    "udp",
    "--orig-dst",
    row.listen(),
    "--orig-port-dst",
    row.id,
    "--reply-src",
    ip.to_owned(),
    "--reply-port-src",
    port.to_owned(),
  ]
  let result = command("conntrack", ["-D", ..filter])
  if result.exit_code > 1 || checked("conntrack", ["-L", ..filter]) != "" {
    fail("stale flows")
  }
}

///|
const UDP_UNIT = "dockhand-relay.service"

///|
const TIMER = "dockhand-relay.timer"

///|
const DERP_UNIT = "dockhand-derp.service"

///|
const KEYS = "dockhand-derp-keys.service"

///|
const UNITS = "/etc/systemd/system/"

///|
fn units(
  entries : Array[@core.Route],
  db : String,
  exe : String,
) -> Map[String, String] {
  let files : Map[String, String] = Map([])
  if entries.any(r => r.id != "derp") {
    files[UDP_UNIT] = (
      $|[Unit]
      $|Description=Reconcile approved Dockhand UDP listeners
      $|After=network-online.target tailscaled.service
      $|[Service]
      $|Type=oneshot
      $|ExecStart=\{exe} relay sync --db \{db}
      $|
    )
    files[TIMER] = (
      #|[Unit]
      #|Description=Refresh Dockhand UDP listeners
      #|[Timer]
      #|OnBootSec=5
      #|OnUnitInactiveSec=20
      #|AccuracySec=1
      #|[Install]
      #|WantedBy=timers.target
      #|
    )
  }
  if entries.iter().find_first(r => r.id == "derp") is Some(d) {
    files[KEYS] = key_unit(db, d)
    files[DERP_UNIT] = derp_unit(db, d)
  }
  files
}

///|
priv struct UnitChange {
  name : String
  data : String
}

///|
async fn unit_state(name : String) -> Array[StringView] {
  checked("systemctl", [
    "show", "--property=FragmentPath,DropInPaths,LoadState,ActiveState,UnitFileState",
    name,
  ])
  .split("\n")
  .collect()
}

///|
async fn unit_changes(
  old : Map[String, String],
  next : Map[String, String],
  retry : Bool,
) -> Array[UnitChange] {
  let changes = []
  for name in [UDP_UNIT, TIMER, KEYS, DERP_UNIT] {
    if !old.contains(name) && !next.contains(name) {
      continue
    }
    let path = UNITS + name
    let data = next.get(name).unwrap_or("")
    let state = unit_state(name)
    guard state.contains("DropInPaths=") else { fail("override") }
    if @fs.exists(path) {
      guard @fs.kind(path, follow_symlink=false) == Regular &&
        (
          state.contains(("FragmentPath=" + path)[:]) ||
          state.contains("LoadState=not-found")
        ) else {
        fail("unit path")
      }
      let current = @fs.read_text(path)
      guard old.get(name) == Some(current) || (retry && data == current) else {
        fail("foreign unit")
      }
      if current == data &&
        (
          name == UDP_UNIT ||
          (
            state.contains("ActiveState=active") &&
            (name == KEYS || state.contains("UnitFileState=enabled"))
          )
        ) {
        continue
      }
    } else {
      guard state.contains("LoadState=not-found") &&
        state.contains("ActiveState=inactive") else {
        fail("shadowed")
      }
      if data == "" {
        continue
      }
    }
    changes.push({ name, data, })
  }
  changes
}

///|
async fn apply_units(changes : Array[UnitChange]) -> Unit {
  if changes.is_empty() {
    return
  }
  let derp = changes.any(c => c.name == DERP_UNIT || c.name == KEYS)
  if derp && @fs.exists(UNITS + DERP_UNIT) {
    ctl(["disable", "--now", DERP_UNIT])
  }
  if derp && @fs.exists(UNITS + KEYS) {
    ctl(["stop", KEYS])
  }
  for c in changes {
    if c.data == "" {
      if c.name == TIMER {
        ctl(["disable", "--now", TIMER])
      }
      @fs.remove(UNITS + c.name, allow_missing=true)
    } else {
      atomic_file(UNITS + c.name, @utf8.encode(c.data), 0o644)
    }
  }
  ctl(["daemon-reload"])
  if changes.any(c => c.name == TIMER && c.data != "") {
    ctl(["enable", "--now", TIMER])
  }
  if derp && @fs.exists(UNITS + DERP_UNIT) {
    ctl(["enable", "--now", DERP_UNIT])
  }
}
