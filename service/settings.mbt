///|
/// Holder-only. Never deserialize a Settings action from an operator request.
pub async fn mac_settings(args : Array[String]) -> @core.Answer {
  if args is ["handoff", service, target] {
    return app_permission(service, target, handoff=true)
  }
  let valid = match args {
    ["open", page] => settings_pages.contains(page)
    ["view", "dock"] => true
    ["set", "dock", "animate", "on" | "off", token, .. rest] =>
      (rest is [] || rest is ["--dry-run"]) &&
      token.split(".").collect() is [stamp, hash] &&
      stamp.length() > 0 &&
      stamp.length() <= 12 &&
      stamp.iter().all(c => c is ('0'..<='9')) &&
      hash.length() == 64 &&
      hash.iter().all(c => c is ('0'..<='9' | 'a'..<='f'))
    _ => false
  }
  guard valid else {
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
  [
    holder_boundary,
    here_session,
    desktop_session,
    "pages = " + ToJson::to_json(settings_pages).stringify(),
    settings_ax,
    settings_dock,
    settings_action,
  ].join("\n")
}

///|
let settings_pages : Map[String, String] = {
  "sharing": "com.apple.Sharing-Settings.extension",
  "dock": "com.apple.Desktop-Settings.extension",
  "screen-recording": "com.apple.preference.security?Privacy_ScreenCapture",
  "remote-desktop": "com.apple.settings.PrivacySecurity.extension?Privacy_RemoteDesktop",
  "accessibility": "com.apple.preference.security?Privacy_Accessibility",
  "automation": "com.apple.preference.security?Privacy_Automation",
  "full-disk-access": "com.apple.preference.security?Privacy_AllFiles",
}

///|
let settings_action : String =
  #|settings = Path('/System/Applications/System Settings.app')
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
  #|    if args[0] in ('view','set'):
  #|        fd = os.open(home,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
  #|        try:
  #|            fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
  #|            return control(args,row)
  #|        finally:
  #|            os.close(fd)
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
