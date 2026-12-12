///|
/// Pinned executables are immutable. A changed PATH cannot affect rollback.
fn Manager::pin(self : Manager, hash : String) -> String raise {
  guard hash.length() == 64 &&
    hash.iter().all(c => c is ('0'..<='9' | 'a'..<='f')) else {
    fail("bad pin")
  }
  self.home + "/.local/share/dockhand/bin/rex-" + hash
}

///|
fn Manager::rex_unit(self : Manager, hash : String) -> String raise {
  let exe = self.pin(hash)
  if self.mac {
    (
      $|<?xml version="1.0" encoding="UTF-8"?>
      $|<plist version="1.0"><dict>
      $|<key>Label</key><string>\{REX_LABEL}</string>
      $|<key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
      $|<key>StandardErrorPath</key><string>\{self.home}/.local/share/dockhand/rex.log</string>
      $|<key>ProgramArguments</key><array><string>\{exe}</string>
      $|<string>server</string><string>run</string><string>--restore</string><string>--tailscale</string>
      $|</array></dict></plist>
    )
  } else {
    (
      $|[Unit]
      $|Description=Dockhand Rex
      $|[Service]
      $|ExecStart="\{exe}" server run --restore --tailscale
      $|Restart=on-failure
      $|RestartSec=10
      $|[Install]
      $|WantedBy=default.target
      $|
    )
  }
}

///|
async fn rex_version(path : String) -> String {
  guard @json.parse(rex_read(path, ["version", "--json"]))
    is { "rex_version": String(v), .. } else {
    fail("invalid version")
  }
  safe_rex_field(v)
}

///|
async fn Manager::check_pin(self : Manager, hash : String) -> String {
  let path = self.pin(hash)
  guard @fs.kind(path, follow_symlink=false) == Regular &&
    digest(@fs.read_binary(path)) == hash else {
    fail("pin changed")
  }
  rex_version(path)
}

///|
async fn Manager::stage_rex(
  self : Manager,
  hash : String,
  source : String,
  version : String,
) -> Unit {
  let path = self.pin(hash)
  if !@fs.exists(path) {
    let bytes = @fs.read_binary(source)
    guard digest(bytes) == hash else { fail("changed candidate") }
    @fs.mkdir(
      self.home + "/.local/share/dockhand/bin",
      recursive=true,
      allow_existing=true,
    )
    atomic_file(path, bytes, 0o700)
  }
  guard self.check_pin(hash) == version else { fail("changed build") }
}

///|
async fn Manager::start_rex(self : Manager, hash : String) -> Unit {
  @fs.mkdir(self.dir, recursive=true, allow_existing=true)
  atomic_file(self.rex_path(), @utf8.encode(self.rex_unit(hash)), 0o600)
  if self.mac {
    self.ctl(["bootstrap", "gui/\{uid()}", self.rex_path()])
  } else {
    self.ctl(["daemon-reload"])
    self.ctl(["enable", "--now", REX_LABEL + ".service"])
  }
}

///|
/// Only the standard desktop job has a known, restorable plist.
fn Manager::desktop(self : Manager, before : @core.RexView) -> String raise {
  let label = "com.superlogical.rex.server." + before.endpoint_hash
  guard self.mac && before.manager == label else { fail("unknown owner") }
  self.home +
  "/Library/Application Support/rex/servers/" +
  before.endpoint_hash +
  "/" +
  label +
  ".plist"
}

///|
async fn Manager::stop_rex(self : Manager, before : @core.RexView) -> Unit {
  guard self.observe_rex() == before else { fail("work changed") }
  if before.manager == "" {
    return
  }
  if self.mac {
    self.ctl(["bootout", "gui/\{uid()}/\{before.manager}"])
  } else {
    self.ctl(["disable", "--now", REX_LABEL + ".service"])
  }
  for i = 0; i < 20; i = i + 1 {
    let now = self.observe_rex()
    if now.socket == "absent" && now.manager == "" {
      return
    }
    if now.pid > 0 && now.pid != before.pid {
      break
    }
    @async.sleep(100)
  }
  fail("socket still occupied")
}

///|
async fn Manager::accept_rex(
  self : Manager,
  before : @core.RexView,
  label : String,
  version : String,
  rollback~ : Bool = false,
) -> @core.RexView {
  for i = 0; i < 25; i = i + 1 {
    let v = self.observe_rex()
    if v.pid > 0 && v.manager_pid > 0 && v.pid != v.manager_pid {
      break
    }
    if v.verified() &&
      (
        (before.host != "" && v.host != before.host) ||
        (before.node != "" && v.node != "" && v.node != before.node) ||
        v.version != version
      ) {
      break
    }
    if v.replaces(before, label, version, rollback~) {
      return v
    }
    @async.sleep(200)
  }
  fail("verification failed")
}

///|
/// Copy the stopped server's own snapshot only. Keep the Tailscale state,
/// login material and configuration in place, outside the backup.
async fn Manager::backup_rex(
  self : Manager,
  v : @core.RexView,
  ticket : String,
) -> String {
  if v.endpoint_hash == "" {
    return ""
  }
  let dir = self.home +
    (if self.mac { "/Library/Application Support" } else { "/.local/state" }) +
    "/rex/servers/" +
    v.endpoint_hash
  let snapshot = dir + "/snapshot"
  if !@fs.exists(snapshot) {
    guard v.sessions.is_empty() else { fail("missing snapshot") }
    return ""
  }
  guard @fs.kind(snapshot, follow_symlink=false) == Directory else {
    fail("unexpected snapshot")
  }
  let backup = dir + "/dockhand-" + ticket
  @fs.mkdir(backup, permission=0o700)
  guard command("cp", ["-R", snapshot, backup]).exit_code == 0 else {
    fail("snapshot failed")
  }
  dir
}

///|
/// Never displace work started by a rival, or tear down a newly busy
/// candidate just to make rollback succeed.
async fn Manager::rollback_rex(
  self : Manager,
  before : @core.RexView,
  pin : String,
  backup : String,
  ticket : String,
) -> Unit {
  let now = self.observe_rex()
  if now.manager == REX_LABEL && now.verified() && !now.busy() {
    self.stop_rex(now)
  }
  guard self.observe_rex().socket == "absent" else { fail("occupied") }
  if backup != "" {
    let snapshot = backup + "/snapshot"
    let dir = backup + "/dockhand-" + ticket
    if @fs.exists(snapshot) {
      @fs.rename(snapshot, dir + "/failed")
    }
    @fs.rename(dir + "/snapshot", snapshot)
  }
  if before.manager != "" && before.manager != REX_LABEL {
    @fs.remove(self.rex_path(), allow_missing=true)
    self.ctl(["bootstrap", "gui/\{uid()}", self.desktop(before)])
  } else if pin != "" {
    self.start_rex(pin)
  } else {
    @fs.remove(self.rex_path(), allow_missing=true)
    return
  }
  self.accept_rex(before, before.manager, before.version, rollback=true)
  |> ignore
}
