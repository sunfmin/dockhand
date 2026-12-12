///|
async test "even decrypted backups omit identity, history and active credentials" {
  let store = open_store(":memory:")
  defer store.close()
  store.write(dry_run=false, tx => {
    @operators.issue(
      tx,
      operator="alice",
      role="owner",
      contact="alice@example.invalid",
    )
    |> ignore
    tx.execute("INSERT INTO management VALUES('old/node','dev',42)", [])
    tx.change(kind="management", id="old/node", from=None, to=Some("dev"))
  })
  |> ignore
  let key : Key = { bytes: Bytes::make(32, 0), }
  let before = @operators.now() / 1000L
  let data = store.read(tx => key.archive(tx, intent(tx, "old/node")))
  let after = @operators.now() / 1000L
  guard @json.parse(data) is Object(envelope) &&
    envelope.length() == 3 &&
    envelope.get("sealed") is Some(String(token)) else {
    fail("missing token")
  }
  guard base64url(token) is [0x80, i64be(seconds), ..] else {
    fail("missing Fernet timestamp")
  }
  assert_true(before <= seconds && seconds <= after)
  assert_eq(@json.parse(@utf8.decode(key.unseal(token))), {
    "kind": "dockhand.backup",
    "version": 1,
    "schema": 11,
    "duties": "dev",
    "revision": "42",
    "cursor": "2",
  })
}

///|
async test "online backup reads the last committed enrollment under an open writer" {
  let dir = @fs.tmpdir(prefix="online-")
  defer @fs.remove(dir, recursive=true)
  let key : Key = { bytes: Bytes::make(32, 0), }
  let db = dir + "/store"
  open_store(db).close()
  let writer = @sqlite.SqliteDriver::open(db)
  defer writer.close()
  writer.exec_script(
    (
      #|INSERT INTO management VALUES ('net-a/self','dev',1);
      #|BEGIN IMMEDIATE;
      #|UPDATE management SET duties='proxy',revision=2;
    ),
  )
  for duties in ["dev", "proxy"] {
    let reader = open_store(db, reading=true)
    defer reader.close()
    let archive = reader.read(tx => {
      assert_eq(tx.query("PRAGMA query_only", [])[0].int(0), 1)
      key.archive(tx, intent(tx, "net-a/self"))
    })
    guard @core.sealed_token(@json.parse(archive)) is Ok(token) &&
      @json.parse(@utf8.decode(key.unseal(token)))
      is { "duties": String(observed), .. } else {
      fail("no snapshot")
    }
    assert_eq(observed, duties)
    if duties == "dev" {
      writer.commit()
    }
  }
}
