///|
/// Open a current store for reads alongside a WAL writer. The normal
/// migration path takes BEGIN IMMEDIATE even when the schema is current.
/// Return None when initialization or an upgrade is still needed.
pub async fn open_current(
  path : String,
  known~ : Int32,
) -> Store? raise StoreError {
  guard (@fs.exists(path) catch { _ => false }) else { return None }
  let conn = guarded(() => @sqlite.SqliteDriver::open(path))
  errdefer conn.close()
  let at = guarded(() => {
    conn.exec_script("PRAGMA query_only=ON; PRAGMA busy_timeout=5000")
    version(conn)
  })
  if at > known {
    raise Newer(version=at, known~)
  }
  if at == known {
    return Some({ conn, })
  }
  conn.close()
  None
}
