///|
async test "relay inventory starts in observation on both transports" {
  with_served(s => {
    for via in [s.here, ["--server", s.url, ..s.access]] {
      let before = answered([..via, "relay", "ls"])
      assert_true(
        before is { "relay": "ls", "entries": [], "pending": False, .. },
      )
      assert_eq(
        ran(
          [
            ..via, "relay", "deploy", "41000", "--public", "1.2.3.4", "--to", "127.0.0.1:80",
          ],
        ).0,
        2,
      )
    }
  })
}

///|
async test "opening relay inventory preserves Rex recovery, patrol and transfer state from schema seven" {
  with_store(db => {
    let previous = @db.open(db, migrations=@core.migrations[:7].to_owned())
    previous.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO rex(uid,pending,expected,revision) VALUES(501,'restore','prior',3)",
        [],
      )
      tx.execute("UPDATE schedule SET rotation=3 WHERE object='network'", [])
      tx.execute(
        "INSERT INTO transfers VALUES('sample','example/node',123,'done')",
        [],
      )
    })
    |> ignore
    previous.close()
    assert_true(
      answered(["--db", db, "relay", "ls"])
      is { "entries": [], "pending": False, .. },
    )
    let current = @db.open(db, migrations=@core.migrations)
    defer current.close()
    current.read(tx => {
      let rex = tx.query(
          "SELECT pending,expected,revision FROM rex WHERE uid=501",
          [],
        )[0]
      assert_eq((rex.text(0), rex.text(1), rex.int(2)), ("restore", "prior", 3))
      assert_eq(
        tx.query("SELECT rotation FROM schedule WHERE object='network'", [])[0].int(
          0,
        ),
        3,
      )
      assert_eq(
        tx.query("SELECT request_key FROM transfers", [])[0].text(0),
        "sample",
      )
    })
  })
}
