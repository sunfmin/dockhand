///|
async fn mac_platform() -> Result[Unit, String] {
  match inspect_local("uname", ["-s"]) {
    Ok(os) if os.trim() == "Darwin" => Ok(())
    Ok(_) => Err("unsupported")
    Err(reason) => Err(reason)
  }
}

///|
fn desktop_failure(
  command : String,
  fix : String,
  reason~ : String = "unavailable",
) -> @core.Answer {
  report({
    "mac": Json::string(command),
    "status": if reason == "unsupported" {
      "unsupported"
    } else {
      "unavailable"
    },
    "fix": Json::string(fix),
  })
}

///|
/// Keep stdout on the original terminal for the exact same foreground test
/// as here. The isolated reader returns its projection on a private pipe.
/// No holder observations enter a Request or the machine report.
pub async fn mac_desktop() -> @core.Answer {
  let retry = "Run dockhand mac desktop status as the signed-in account with its own home and /usr/bin/python3 on the target Mac."
  if mac_platform() is Err(reason) {
    return desktop_failure("desktop", retry, reason~)
  }
  let result = @async.with_timeout_opt(20000, () => {
    @process.run(
      "/usr/bin/python3",
      ["-I", "-S", "-c", desktop_script()],
      stdin=Empty,
      stdout=Inherit,
      stderr=Collect,
      cancel_handler=@process.hard_cancel(),
    )
  }) catch {
    _ => None
  }
  guard result is Some(p) &&
    p.exit_code == 0 &&
    (@json.parse(p.stderr_text()) catch { _ => Json::null() }) is Object(fields) &&
    fields.get("next") is Some(Array(steps)) else {
    return desktop_failure("desktop", retry)
  }
  let mdm = mdm_status()
  fields["mdm"] = Json::string(mdm)
  if mdm != "enrolled" {
    steps.push(
      "Check profiles status -type enrollment with the administrator. Finish Hexnode enrollment if this Mac should be managed.",
    )
  }
  let grants : Map[String, Json] = Map([])
  for (key, grant, fix) in screen_grants() {
    grants[key] = Json::string(grant.unwrap_or("unavailable"))
    if !(grant is Ok("granted")) {
      steps.push(Json::string(fix))
    }
  }
  fields["permissions"] = Json::object(grants)
  report(Json::object(fields))
}

///|
fn desktop_script() -> String {
  [holder_boundary, here_session, desktop_session, desktop_action].join("\n")
}

///|
let desktop_session : String =
  #|import plistlib, socket, time
  #|
  #|def read(*args):
  #|    try:
  #|        p = subprocess.run(args, env=clean, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
  #|                           stderr=subprocess.DEVNULL, timeout=2)
  #|        return p.returncode, p.stdout
  #|    except (OSError, subprocess.SubprocessError):
  #|        return None, b''
  #|
  #|def console_session(strict=False):
  #|    code, data = read('/usr/sbin/ioreg','-a','-l','-d','1')
  #|    if code == 0:
  #|        try:
  #|            rows = plistlib.loads(data)['IOConsoleUsers']
  #|            active = [r for r in rows if r.get('kCGSSessionOnConsoleKey') is True]
  #|            mine = [r for r in active if r.get('kCGSSessionUserIDKey') == uid]
  #|            if (not strict or len(active)==1) and len(mine)==1 and mine[0].get('kCGSessionLoginDoneKey') is True:
  #|                return mine[0]
  #|        except Exception:
  #|            pass
  #|    return {}
  #|
  #|def lock_state(row):
  #|    locked = row.get('CGSSessionScreenIsLocked')
  #|    return 'locked' if locked is True else 'unlocked' if locked is False else 'unknown'
  #|
  #|def launch(label):
  #|    code, data = read('/bin/launchctl','print',label)
  #|    if code in (113,125):
  #|        return 'absent'
  #|    if code != 0 or not data.startswith(label.encode()+b' = {'):
  #|        return 'unknown'
  #|    if label.startswith('gui/'):
  #|        return 'present'
  #|    for line in data.splitlines():
  #|        if line.strip() == b'state = not running':
  #|            return 'not_running'
  #|        if line.strip() == b'state = running':
  #|            return 'running'
  #|    return 'loaded'
  #|

///|
let desktop_action : String =
  #|def banner():
  #|    end = time.monotonic()+1
  #|    try:
  #|        with socket.create_connection(('127.0.0.1',5900),timeout=1) as conn:
  #|            data = b''
  #|            while len(data)<12:
  #|                left = end-time.monotonic()
  #|                if left <= 0:
  #|                    return 'timeout'
  #|                conn.settimeout(left)
  #|                chunk = conn.recv(12-len(data))
  #|                if not chunk:
  #|                    return 'invalid'
  #|                data += chunk
  #|            if re.fullmatch(rb'RFB [0-9]{3}\.[0-9]{3}\n',data):
  #|                return data[:-1].decode()
  #|            return 'invalid'
  #|    except (socket.timeout, TimeoutError):
  #|        return 'timeout'
  #|    except ConnectionRefusedError:
  #|        return 'refused'
  #|    except OSError:
  #|        return 'unavailable'
  #|
  #|def peekaboo():
  #|    tool = shutil.which('peekaboo')
  #|    def query(kind):
  #|        if tool:
  #|            code, data = read(tool,kind,'status','--json')
  #|            if code == 0:
  #|                try:
  #|                    result = json.loads(data)
  #|                    if result.get('success') is True and isinstance(result.get('data'),dict):
  #|                        return result['data']
  #|                except (AttributeError,ValueError):
  #|                    pass
  #|        return {}
  #|    selected = query('bridge').get('selected')
  #|    source = selected.get('source') if isinstance(selected,dict) else None
  #|    rows = query('permissions').get('permissions')
  #|    def grant(name):
  #|        if isinstance(rows,list):
  #|            values = [r.get('isGranted') for r in rows if isinstance(r,dict) and r.get('name') == name]
  #|            if len(values)==1 and isinstance(values[0],bool):
  #|                return 'granted' if values[0] else 'not_granted'
  #|        return 'unknown'
  #|    return dict(source=source if source in ('local','bridge','remote') else 'unavailable',
  #|                recording=grant('Screen Recording'),accessibility=grant('Accessibility'))
  #|
  #|def command():
  #|    holder()
  #|    here = status()
  #|    console = here['console']
  #|    gui = launch(f'gui/{uid}')
  #|    lock = lock_state(console_session()) if console=='self' else 'unknown'
  #|    sharing = launch('system/com.apple.screensharing')
  #|    rfb = banner()
  #|    steps = []
  #|    if console=='other':
  #|        steps.append('Leave the other session alone. Arrange a switch to your own login at the Mac.')
  #|    if console=='empty' or gui=='absent':
  #|        steps.append('At the login window sign in to your own account to start a GUI session.')
  #|    if lock=='locked':
  #|        steps.append('Unlock your own session at the console or through an authorized login.')
  #|    if sharing in ('unknown','absent') or not rfb.startswith('RFB '):
  #|        steps.append('Ask the administrator to check System Settings > General > Sharing > Screen Sharing and allowed users, then retry.')
  #|    steps.append('After reboot, FileVault preboot may require an authorized person to unlock the disk at the Mac before SSH or Sharing can start.')
  #|    steps.append('Verify remote reachability, login, viewing and control separately from an authorized client.')
  #|    return dict(mac='desktop',status='observed',gui=gui,console=console,lock=lock,
  #|                here={k:here[k] for k in ('desktop','ssh','rex')},sharing=sharing,
  #|                rfb=rfb,peekaboo=peekaboo(),next=steps,resume='dockhand mac desktop status')
  #|
  #|if __name__=='__main__':
  #|    print(json.dumps(command()),file=sys.stderr)
