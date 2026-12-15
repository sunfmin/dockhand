///|
/// Upper bound per local CLI. No inherited server selection, credentials,
/// stdin, session output or unfiltered diagnostics.
pub const PROBE_MS : Int32 = 2000

///|
/// Bound slower reads such as gateway discovery and piped observations.
pub const READ_MS : Int32 = 5000

///|
/// The native runtime sets close-on-exec after creating each pipe. A
/// concurrent spawn can inherit its writer and delay EOF until that child
/// exits. Only hold the lock through spawn, never while draining or waiting.
let probe_launch : @async.Mutex = @async.Mutex()

///|
async fn spawn_probe(
  group : @async.TaskGroup,
  program : String,
  args : Array[String],
) -> @process.Process {
  let env = @env.get_env_vars()
  probe_launch.acquire()
  defer probe_launch.release()
  @process.spawn(
    group,
    program,
    args,
    inherit_env=false,
    extra_env={
      "HOME": env.get("HOME").unwrap_or(""),
      "PATH": env.get("PATH").unwrap_or(""),
    },
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    cancel_handler=@process.hard_cancel(),
  )
}

///|
/// How a local program ended, before a caller reads anything into it. Bytes
/// are what it had printed by then, stdout first.
priv enum LocalRun {
  Exited(Int32, Bytes, Bytes)
  PastLimit(Bytes, Bytes)
  NotRun(String)
}

///|
async fn run_local(
  program : String,
  args : Array[String],
  timeout_ms~ : Int32,
) -> LocalRun {
  let stdout = @buffer.Buffer()
  let stderr = @buffer.Buffer()
  async fn drain(pipe : @process.ReadFromProcess, into : @buffer.Buffer) {
    defer pipe.close()
    while pipe.read() is Some(bytes) {
      into.write_bytesview(bytes)
    }
  }
  let code = @async.with_timeout_opt(timeout_ms, () => {
    let mut code = 0
    @async.with_task_group(group => {
      let child = spawn_probe(group, program, args)
      group.spawn_bg(() => drain(child.stdout, stdout))
      group.spawn_bg(() => drain(child.stderr, stderr))
      code = child.wait()
    })
    code
  }) catch {
    @os_error.OsError(AccessDenied, ..) => return NotRun("denied")
    err => {
      if @async.is_being_cancelled() {
        raise err
      }
      return NotRun("unavailable")
    }
  }
  match code {
    Some(code) => Exited(code, stdout.to_bytes(), stderr.to_bytes())
    None => PastLimit(stdout.to_bytes(), stderr.to_bytes())
  }
}

///|
async fn inspect_local(
  program : String,
  args : Array[String],
  distinguish_absence~ : Bool = false,
  timeout_ms? : Int32,
) -> Result[String, String] {
  let deadline = if program is ("python3" | "upnpc" | "/bin/bash" | "iperf3") ||
    args is ["ping", ..] {
    READ_MS
  } else {
    PROBE_MS
  }
  let (code, stdout, stderr) = match
    run_local(program, args, timeout_ms=timeout_ms.unwrap_or(deadline)) {
    Exited(code, stdout, stderr) => (code, stdout, stderr)
    PastLimit(_, _) => return Err("timeout")
    NotRun(reason) => return Err(reason)
  }
  if code != 0 {
    if args is ["ping", ..] {
      let text = @utf8.decode(stdout) catch { _ => "" }
      if text.contains(" timed out") {
        return Ok(text)
      }
    }
    let reason = @utf8.decode(stderr).to_lower() catch { _ => "" }
    if distinguish_absence &&
      reason.has_prefix("error: rex server is not running\n") {
      return Err("absent")
    }
    return Err(
      if reason.contains("denied") ||
        reason.contains("not permitted") ||
        reason.contains("root") {
        "denied"
      } else {
        "unavailable"
      },
    )
  }
  try {
    let text = @utf8.decode(stdout)
    if program == "upnpc" {
      // Some clients print the end of the table on stderr.
      Ok(text + "\n" + @utf8.decode(stderr))
    } else {
      Ok(text)
    }
  } catch {
    _ => Err("invalid")
  }
}

///|
async fn tailscale_status() -> Result[String, String] {
  inspect_local("tailscale", ["status", "--json"])
}

///|
async fn rex_status() -> Result[String, String] {
  inspect_local("rex", rex_status_args)
}

///|
/// macOS lsof can exit 1 if either command name is absent. Give each
/// backend its own exit status and deadline, even when both are running.
async fn system_udp() -> Result[String, String] {
  async fn probe(name) {
    inspect_local("lsof", ["-nP", "-a", "-c", name, "-iUDP", "-Fn"])
  }
  let results = @async.all([
    () => probe("tailscaled"),
    () => probe("IPNExtension"),
  ])
  match (results[0], results[1]) {
    (Ok(a), Ok(b)) => Ok(a + "\n" + b)
    (Err(_), other) | (other, Err(_)) => other
  }
}

///|
/// Preserve the matching view for patrol without another status command.
async fn collect_host(
  peer : String,
  side : String,
  relay_port : Int32?,
  initial? : Result[String, String],
) -> (@network.Host, @discovery.View) {
  let start_ms = @env.now().to_double()
  let results = @async.all([
    tailscale_status,
    () => {
      match initial {
        Some(result) => result
        None => rex_status()
      }
    },
    system_udp,
    () => inspect_local("upnpc", ["-l"]),
    () => {
      match inspect_local("sysctl", ["-n", "net.ipv4.ip_forward"]) {
        Err("unavailable") =>
          inspect_local("sysctl", ["-n", "net.inet.ip.forwarding"])
        result => result
      }
    },
    () => {
      match relay_port {
        Some(p) =>
          inspect_local("conntrack", [
            "-L",
            "-p",
            "udp",
            "--dport",
            p.to_string(),
          ])
        None => Err("skipped")
      }
    },
  ])
  let (rex, pid) = @network.rex_status(results[1])
  let rex_udp = match pid {
    Some(pid) =>
      inspect_local("lsof", ["-nP", "-a", "-p", pid.to_string(), "-iUDP", "-Fn"])
    None => Err("unavailable")
  }
  let view = @discovery.status(
    source=side,
    at_ms=start_ms.to_int64(),
    exit_code=0,
    stdout=results[0].unwrap_or(""),
    stderr="",
  )
  let host = @network.project(
    view~,
    side~,
    peer~,
    start_ms~,
    end_ms=@env.now().to_double(),
    status=results[0],
    rex~,
    system_udp=results[2],
    rex_udp~,
    router=results[3],
    forwarding=results[4],
    relay_port~,
    conntrack=results[5],
  )
  (host, view)
}
