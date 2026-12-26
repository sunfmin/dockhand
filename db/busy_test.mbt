///|
async test "a new store another process is writing is waited for, then opened in WAL" {
  @scratch.with_dir("busy", async fn(root) {
    let path = "\{root}/notes.db"
    let other = @sqlite.SqliteDriver::open(path)
    defer other.close()
    other.exec_script("BEGIN IMMEDIATE")
    @async.with_task_group(group => {
      group.spawn_bg(() => {
        @async.sleep(50)
        other.exec_script("COMMIT")
      })
      let store = @db.open(path, migrations=@store.notes)
      store.close()
    })
    let mode = other.query("PRAGMA journal_mode", [])
    assert_eq(mode[0].text(0), "wal")
  })
}
