///|
let owned_executable : String =
  #|def owned_file(name):
  #|    path = Path(name)
  #|    info = path.lstat()
  #|    require(str(path.resolve(strict=True))==name and info.st_uid==uid and stat.S_ISREG(info.st_mode)
  #|            and not info.st_mode & 0o022 and os.access(path,os.X_OK))
  #|    return path,info

///|
/// Keep the exact CLI path out of the bundle query. The SQL parameter is
/// data only. The holder never executes the named file or requests access.
let path_reader : String =
  #|database = 'file:/Library/Application%20Support/com.apple.TCC/TCC.db?mode=ro'
  #|
  #|def command(args):
  #|    holder()
  #|    service, name = args
  #|    path,info = owned_file(name)
  #|    if service!='ScreenCapture':
  #|        return 'unsupported'
  #|    try:
  #|        import sqlite3
  #|        from contextlib import closing
  #|        with closing(sqlite3.connect(database,uri=True,timeout=1)) as db:
  #|            rows = db.execute("SELECT auth_value FROM access WHERE service='kTCCServiceScreenCapture' "
  #|                              "AND client_type=1 AND client=? LIMIT 2",(name,)).fetchall()
  #|    except Exception:
  #|        return 'unreadable'
  #|    require(path.lstat()==info)
  #|    if not rows:
  #|        return 'no_record'
  #|    if len(rows)!=1:
  #|        return 'ambiguous'
  #|    return {0:'not_granted',2:'granted',3:'limited'}.get(rows[0][0],'invalid')
  #|
  #|if __name__=='__main__':
  #|    try:
  #|        print(command(sys.argv[1:]))
  #|    except Exception:
  #|        print('unverified_path')

///|
async fn path_permission(
  service : String,
  path : String,
) -> Result[String, String] {
  match
    inspect_local(
      "/usr/bin/python3",
      [
        "-I",
        "-S",
        "-c",
        [holder_boundary, owned_executable, path_reader].join("\n"),
        service,
        path,
      ],
      timeout_ms=READ_MS,
    ) {
    Ok(out) =>
      match out.trim().to_owned() {
        "not_granted" | "limited" | "granted" as value => Ok(value)
        reason => Err(reason)
      }
    Err(reason) => Err(reason)
  }
}
