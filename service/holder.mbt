///|
/// These actions depend on the caller's terminal, UID and environment.
/// Never run them from an operator request or a server.
pub fn holder(name : String, args : Array[String]) -> Unit {
  let script = if name == "proxy" {
    proxy_script()
  } else {
    holder_script(name)
  }
  exec_proxy(
    @utf8.encode(script + "\u0000"),
    @utf8.encode(ToJson::to_json(args).stringify() + "\u0000"),
  )
}

///|
fn holder_script(name : String) -> String {
  let action = match name {
    "here" =>
      [
        here_session, desktop_session, settings_session, holder_bridge, screen_action,
        viewer_action, screen_owner, screen_secret, screen_unlock, screen_client,
        here_action,
      ].join("\n")
    "sender" =>
      [
        here_session, desktop_session, settings_session, owned_executable, sender_action,
      ].join("\n")
    "tools" => [package_files, tools_action, brew_action].join("\n")
    "back" =>
      [
        holder_write,
        holder_bridge,
        back_action,
        back_peer,
        back_login,
        back_tunnel,
        "dockhand = " + Json::string(@env.args()[0]).stringify(),
      ].join("\n")
    _ => ""
  }
  [holder_boundary, action, holder_main].join("\n")
}

///|
let holder_boundary : String =
  #|import fcntl, hashlib, json, os, pwd, re, shutil, stat, subprocess, sys, tempfile
  #|from pathlib import Path
  #|os.umask(0o077)
  #|uid = os.getuid()
  #|home = Path.home()
  #|root = home/'.dockhand'
  #|system = '/usr/bin:/bin:/usr/sbin:/sbin'
  #|clean = dict(HOME=str(home),PATH=system,LC_ALL='C')
  #|fix = 'Use your own Mac login and home. See dockhand here --help.'
  #|
  #|def require(ok, hint=None):
  #|    global fix
  #|    if not ok:
  #|        if hint:
  #|            fix = hint
  #|        raise ValueError()
  #|
  #|def role():
  #|    if uid == 0:
  #|        return 'root'
  #|    if uid != os.geteuid() or sys.platform != 'darwin':
  #|        return 'unknown'
  #|    try:
  #|        return 'admin' if 80 in os.getgrouplist(pwd.getpwuid(uid).pw_name,os.getgid()) else 'standard'
  #|    except OSError:
  #|        return 'unknown'
  #|
  #|def holder():
  #|    user = pwd.getpwuid(uid)
  #|    require(role() in ('admin','standard') and user.pw_dir==str(home)
  #|            and home.resolve()==home and home.stat().st_uid==uid)
  #|    return user.pw_name

///|
let holder_main : String =
  #|if __name__ == '__main__':
  #|    try:
  #|        print(json.dumps(command(json.loads(sys.argv[1]))))
  #|    except (Exception,KeyboardInterrupt):
  #|        print(json.dumps(dict(error='holder_unavailable',fix=fix)))
  #|        sys.exit(1)

///|
let holder_write : String =
  #|def write(path,data):
  #|    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
  #|        f.write(data if isinstance(data,bytes) else json.dumps(data,ensure_ascii=False).encode())
  #|        f.flush()
  #|        os.fsync(f.fileno())
  #|    os.replace(f.name,path)
  #|
