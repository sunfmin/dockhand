///|
/// Holder-only. Never deserialize a Settings action from an operator request.
pub async fn mac_settings(args : Array[String]) -> @core.Answer {
  guard args is ["open", "sharing"] else {
    return @core.Answer::usage("See dockhand mac settings --help.")
  }
  let failure = fn(status : String) {
    report({
      "mac": "settings",
      "status": Json::string(status),
      "fix": "Check your own login and /usr/bin/python3 with dockhand mac desktop status. Verify the screen before retrying.",
    })
  }
  match inspect_local("uname", ["-s"]) {
    Ok(os) if os.trim() == "Darwin" => ()
    Ok(_) => return failure("unsupported")
    Err(_) => return failure("unavailable")
  }
  guard inspect_local(
      "/usr/bin/python3",
      ["-I", "-S", "-c", settings_script(), ..args],
      timeout_ms=20000,
    )
    is Ok(out) &&
    (@json.parse(out) catch { _ => Json::null() }) is Object(fields) else {
    return failure("unavailable")
  }
  report(Json::object(fields))
}

///|
fn settings_script() -> String {
  [holder_boundary, here_session, desktop_session, settings_action].join("\n")
}

///|
let settings_action : String =
  #|settings = Path('/System/Applications/System Settings.app')
  #|pages = {'sharing':'com.apple.Sharing-Settings.extension'}
  #|handoff = 'Use Standard Screen Sharing on the verified host as yourself. Unlock your session and verify the page in System Settings.'
  #|
  #|def session():
  #|    holder()
  #|    require(status()['console']=='self', 'Check the console with dockhand mac desktop status. Switch to your own login at the Mac.')
  #|    require(launch(f'gui/{uid}')=='present', 'Sign in to your own GUI account at the Mac.')
  #|    row = console_session(strict=True)
  #|    require(row, 'Verify a single completed login on your console with dockhand mac desktop status.')
  #|    return row
  #|
  #|def verify_settings():
  #|    info = plistlib.loads((settings/'Contents/Info.plist').read_bytes())
  #|    require(info['CFBundleIdentifier']=='com.apple.systempreferences' and
  #|            info['CFBundleExecutable']=='System Settings' and settings.resolve(strict=True)==settings,
  #|            'Verify the system copy of System Settings on this Mac.')
  #|
  #|def command(args):
  #|    row = session()
  #|    verify_settings()
  #|    verb, page = args
  #|    require(verb=='open' and page in pages)
  #|    code, _ = read('/usr/bin/open','-a',str(settings),'x-apple.systempreferences:'+pages[page])
  #|    require(code==0, handoff)
  #|    return dict(mac='settings',page=page,status='requested',lock=lock_state(row),next=handoff)
  #|
  #|if __name__=='__main__':
  #|    try:
  #|        answer = command(sys.argv[1:])
  #|    except Exception:
  #|        answer = dict(mac='settings',status='unavailable',fix=fix)
  #|    print(json.dumps(answer))
