///|
/// Upper bound per local CLI. No inherited server selection, credentials,
/// stdin, session output or unfiltered diagnostics.
pub const PROBE_MS : Int32 = 2000

///|
/// Bound slower reads such as gateway discovery and piped observations.
pub const READ_MS : Int32 = 5000

///|
async fn inspect_local(
  program : String,
  args : Array[String],
  distinguish_absence~ : Bool = false,
  timeout_ms? : Int32,
) -> Result[String, String] {
  let env = @env.get_env_vars()
  let deadline = if program is ("python3" | "upnpc" | "/bin/bash" | "iperf3") ||
    args is ["ping", ..] {
    READ_MS
  } else {
    PROBE_MS
  }
  let result = @async.with_timeout_opt(timeout_ms.unwrap_or(deadline), () => {
    @process.run(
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
      accepted_exit_code=_ => true,
    )
  }) catch {
    @os_error.OsError(AccessDenied, ..) => return Err("denied")
    err => {
      if @async.is_being_cancelled() {
        raise err
      }
      return Err("unavailable")
    }
  }
  guard result is Some(r) else { return Err("timeout") }
  if r.exit_code != 0 {
    if args is ["ping", ..] {
      let text = r.stdout_text() catch { _ => "" }
      if text.contains(" timed out") {
        return Ok(text)
      }
    }
    let reason = r.stderr_text().to_lower() catch { _ => "" }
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
    let text = r.stdout_text()
    if program == "upnpc" {
      // Some clients print the end of the table on stderr.
      Ok(text + "\n" + r.stderr_text())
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
    () => {
      inspect_local("lsof", [
        "-nP", "-a", "-c", "tailscaled", "-c", "IPNExtension", "-iUDP", "-Fn",
      ])
    },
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
