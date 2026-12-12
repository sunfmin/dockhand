///|
extern "c" fn uid() -> Int32 = "getuid"

///|
priv struct Manager {
  mac : Bool
  home : String
  db : String
  dir : String
  path : String
}

///|
const LABEL = "org.dockhand.scheduler"

///|
async fn command(
  program : String,
  args : Array[String],
) -> @process.ProcessResult {
  let env = @env.get_env_vars()
  env.remove("REX_SERVER")
  env.remove("REX_BLOCK")
  env.remove("DOCKHAND_SERVER")
  env.remove("DOCKHAND_OPERATOR_TOKEN")
  env.remove("DOCKHAND_BACKUP_KEY")
  @async.with_timeout(READ_MS, () => {
    @process.run(
      program,
      args,
      inherit_env=false,
      extra_env=env,
      stdin=Empty,
      stdout=Collect,
      stderr=Discard,
      accepted_exit_code=_ => true,
      cancel_handler=@process.hard_cancel(),
    )
  })
}

///|
async fn manager(db : String) -> Manager {
  let home = @env.get_env_var("HOME").unwrap_or("")
  let mac = match command("uname", ["-s"]).stdout_text().trim() {
    "Darwin" => true
    "Linux" => false
    _ => fail("unsupported manager")
  }
  let dir = if mac {
    home + "/Library/LaunchAgents"
  } else {
    @env.get_env_var("XDG_CONFIG_HOME").unwrap_or(home + "/.config") +
    "/systemd/user"
  }
  let db = @fs.realpath(db)
  for path in [home, db, dir] {
    guard path.has_prefix("/") &&
      path
      .iter()
      .all(c => {
        c >= ' ' && !(c is ('"' | '\\' | '$' | '%' | '<' | '>' | '&' | ':'))
      }) else {
      fail("unsafe unit path")
    }
  }
  let path = dir + "/" + LABEL + (if mac { ".plist" } else { ".service" })
  { mac, home, db, dir, path, }
}

///|
fn Manager::binary(self : Manager, build : String) -> String {
  "\{self.home}/.local/share/dockhand/bin/dockhand-\{build}"
}

///|
/// Only fixed arguments, the database and an allowlisted search path
/// survive into the user manager. Never snapshot the operator environment.
fn Manager::unit(self : Manager, build : String) -> String {
  let exe = self.binary(build)
  let path = "\{self.home}/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
  if self.mac {
    (
      $|<?xml version="1.0" encoding="UTF-8"?>
      $|<plist version="1.0"><dict>
      $|<key>Label</key><string>\{LABEL}</string>
      $|<key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
      $|<key>EnvironmentVariables</key><dict><key>PATH</key><string>\{path}</string></dict>
      $|<key>ProgramArguments</key><array><string>\{exe}</string>
      $|<string>service</string><string>run</string><string>--db</string><string>\{self.db}</string>
      $|</array></dict></plist>
    )
  } else {
    (
      $|[Unit]
      $|Description=Dockhand scheduler
      $|[Service]
      $|Type=exec
      $|Environment="PATH=\{path}"
      $|ExecStart="\{exe}" service run --db "\{self.db}"
      $|Restart=always
      $|RestartSec=10
      $|[Install]
      $|WantedBy=default.target
      $|
    )
  }
}

///|
async fn Manager::ctl(self : Manager, args : Array[String]) -> Unit {
  let r = if self.mac {
    command("launchctl", args)
  } else {
    command("systemctl", ["--user", ..args])
  }
  if r.exit_code != 0 {
    fail("manager refused")
  }
}

///|
async fn Manager::state(self : Manager) -> String {
  if self.mac {
    let r = command("launchctl", ["print", "gui/\{uid()}/\{LABEL}"])
    if r.exit_code == 113 {
      return "stopped"
    }
    if r.exit_code != 0 {
      fail("launchd unavailable")
    }
    if r.stdout_text().contains("state = running") {
      "running"
    } else {
      "loaded"
    }
  } else {
    let r = command("systemctl", [
      "--user",
      "show",
      "--property=LoadState,ActiveState,UnitFileState",
      LABEL + ".service",
    ])
    let fields = r.stdout_text().split("\n").collect()
    if r.exit_code == 4 && fields.contains("LoadState=not-found") {
      return "stopped"
    }
    guard r.exit_code == 0 else { fail("user bus unavailable") }
    let active = fields.contains("ActiveState=active")
    let enabled = fields.contains("UnitFileState=enabled")
    if active && enabled {
      "running"
    } else if !enabled && fields.contains("ActiveState=inactive") {
      "stopped"
    } else {
      "loaded"
    }
  }
}

///|
async fn atomic_file(path : String, contents : Bytes, mode : Int32) -> Unit {
  let temp = path + ".new"
  @fs.remove(temp, allow_missing=true)
  @fs.write_binary(
    temp,
    contents,
    permission=mode,
    create_mode=CreateNew,
    sync=Full,
  )
  @fs.rename(temp, path, replace=true)
}

///|
async fn build_of(exe : String) -> String {
  let r = command(exe, ["--version"])
  guard r.exit_code == 0 &&
    r.stdout_text().trim().strip_prefix("dockhand ") is Some(build) &&
    !build.is_empty() &&
    build
    .iter()
    .all(c => c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '.' | '+' | '-')) else {
    fail("invalid build")
  }
  build.to_owned()
}

///|
/// A valid version alone cannot prove that the old CLI still reads the
/// current store after migrations.
async fn Manager::compatible(self : Manager, build : String) -> Bool {
  let exe = self.binary(build)
  if build_of(exe) != build {
    return false
  }
  let r = command(exe, ["service", "status", "--db", self.db])
  r.exit_code == 0 &&
  @json.parse(r.stdout_text())
  is { "service": "status", "build": String(previous), .. } &&
  previous == build
}

///|
async fn Manager::stage(self : Manager, exe : String, build : String) -> Unit {
  let path = self.binary(build)
  let bytes = @fs.read_binary(exe)
  if !@fs.exists(path) {
    @fs.mkdir(
      self.home + "/.local/share/dockhand/bin",
      recursive=true,
      allow_existing=true,
    )
    atomic_file(path, bytes, 0o700)
  }
  guard @fs.read_binary(path) == bytes && build_of(path) == build else {
    fail("build mismatch")
  }
}

///|
/// Stop also removes the launch-at-login entry. The pinned executable
/// stays installed until uninstall. A retry converges from any prefix.
async fn Manager::apply(
  self : Manager,
  target : String,
  build : String,
) -> Unit {
  let running = target == "running"
  let domain = "gui/\{uid()}"
  let label = LABEL + ".service"
  if self.state() != "stopped" {
    self.ctl(
      if self.mac {
        ["bootout", domain + "/" + LABEL]
      } else {
        ["disable", "--now", label]
      },
    )
  }
  if running {
    @fs.mkdir(self.dir, recursive=true, allow_existing=true)
    atomic_file(self.path, @utf8.encode(self.unit(build)), 0o600)
  } else {
    @fs.remove(self.path, allow_missing=true)
  }
  if !self.mac {
    self.ctl(["daemon-reload"])
  }
  if running {
    self.ctl(
      if self.mac {
        ["bootstrap", domain, self.path]
      } else {
        ["enable", "--now", label]
      },
    )
  }
  for retry = 0; retry < 20; retry = retry + 1 {
    if self.state() == (if running { "running" } else { "stopped" }) {
      return
    }
    @async.sleep(100)
  }
  fail("unit verification failed")
}
