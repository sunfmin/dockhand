///|
async test "backup carries only portable intent and verifies without a live store" {
  with_store(db => {
    let here = ["--db", db]
    let created = answered(
      [
        ..here, "enroll", "net-a/self", "--duties", "dev,rex", "--reason", "setup",
        "--if-revision", "0",
      ],
    )
    assert_true(created is { "changed": True, .. })
    let archive = answered([..here, "backup"])
    assert_true(
      archive
      is { "kind": "dockhand.backup", "version": 1, "sealed": String(_), .. },
    )
    let file = db + ".backup"
    @fs.write_text(file, archive.stringify())
    let report = answered(["--db", db + ".absent", "verify", file])
    assert_true(
      report
      is {
        "verified": True,
        "duties": "dev,rex",
        "revision": "1",
        "cursor": "1",
        ..
      },
    )
    assert_false(@fs.exists(db + ".absent"))
  })
}

///|
async test "restore binds self and archive, retains an encrypted rollback and advances local revisions" {
  with_served(s => {
    let db = s.here[1]
    let remote = ["--server", s.url, ..s.access]
    let original = [
      "enroll", "net-a/self", "--duties", "dev,rex", "--reason", "setup",
    ]
    answered([..s.here, ..original, "--if-revision", "0"]) |> ignore
    let archive = answered([..remote, "backup"])
    let file = db + ".backup"
    @fs.write_text(file, archive.stringify())
    let restore = ["restore", file, "--host", "net-a/self"]
    assert_true(answered([..remote, ..restore]) is { "changed": False, .. })
    answered(
      [
        ..s.here,
        "enroll",
        "net-a/self",
        "--duties",
        "proxy",
        "--reason",
        "maintenance",
        "--if-revision",
        "1",
      ],
    )
    |> ignore
    assert_eq(ran([..remote, "restore", file]).0, 2)
    assert_eq(ran([..remote, "restore", file, "--host", "net-a/peer"]).0, 28)
    let before = answered([..s.here, "db", "export"])
    let preview = answered([..remote, ..restore, "--dry-run"])
    assert_true(
      preview
      is {
        "changed": True,
        "before": { "duties": "proxy", "revision": 2, .. },
        "after": { "duties": "dev,rex", "revision": 3, .. },
        ..
      },
    )
    assert_eq(answered([..s.here, "db", "export"]), before)
    let plan = reviewed_command([..remote, ..restore])
    let id = plan.last().unwrap()
    assert_eq(ran([..s.here, ..restore, "--confirm", id]).0, 29)
    @fs.write_text(file, answered([..s.here, "backup"]).stringify())
    assert_eq(ran(plan).0, 29)
    @fs.write_text(file, archive.stringify())
    let result = answered(plan)
    assert_eq(field(result, "rollback"), id)
    assert_eq(ran(plan).0, 30)
    assert_true(answered([..s.here, ..restore]) is { "changed": False, .. })
    let after = answered([..s.here, "db", "export"])
    guard after
      is {
        "tables": {
          "management": [{ "duties": "dev,rex", "revision": 3, .. }],
          "rollbacks": [{ "plan": String(saved), .. }],
          "audit": Array(rows),
          ..
        },
        ..
      } else {
      fail("restore not committed")
    }
    assert_eq(saved, id)
    assert_true(
      rows.any(row => {
        field(row, "request").contains("\"rollback\":\"" + id + "\"")
      }),
    )
    let logs = @fs.read_text(s.err) + Json::array(rows).stringify()
    for
      secret in [
        field(archive, "sealed"),
        s.access.last().unwrap(),
        "synthetic-secret-diagnostic",
        "A".repeat(43),
      ] {
      assert_false(logs.contains(secret))
    }
    let rollback = answered([..remote, "backup", "--rollback", id])
    @fs.write_text(file, rollback.stringify())
    assert_true(
      answered([..remote, "verify", file])
      is { "duties": "proxy", "revision": "2", .. },
    )
    let stale = reviewed_command([..s.here, ..restore])
    guard result is { "undo": [String(undo)], .. } else { fail("no undo") }
    assert_true(
      answered([..s.here, ..args_of(undo)])
      is { "after": { "duties": "proxy", "revision": 4, .. }, .. },
    )
    assert_eq(ran(stale).0, 32)
    answered([..s.here, ..original, "--if-revision", "4"]) |> ignore
    assert_true(
      answered(reviewed_command([..s.here, ..restore]))
      is { "after": { "duties": "proxy", "revision": 6, .. }, .. },
    )
  })
}

///|
async test "damaged and incompatible restores fail before touching the destination" {
  with_store(db => {
    let here = ["--db", db]
    let archive = answered([..here, "backup"])
    let token = field(archive, "sealed")
    let bad = token[:48].to_owned() +
      (if token[48:49] == "A" { "B" } else { "A" }) +
      token[49:].to_owned()
    let file = db + ".broken"
    answered(
      [
        ..here, "enroll", "net-a/self", "--duties", "rex", "--reason", "setup", "--if-revision",
        "0",
      ],
    )
    |> ignore
    let before = answered([..here, "db", "export"])
    for
      (data, code) in [
        (archive.stringify().replace(old=token, new=bad), 14),
        (archive.stringify().replace(old=token, new=token[:60].to_owned()), 14),
        (archive.stringify().replace(old="dockhand.backup", new="other"), 33),
        (
          archive.stringify().replace(old="\"version\":1", new="\"version\":9"),
          34,
        ),
        (archive.stringify().replace(old="{", new="{\"extra\":1,"), 35),
        ("{", 14),
        ("x".repeat(65537), 12),
      ] {
      @fs.write_text(file, data)
      for args in [["verify", file], ["restore", file, "--host", "net-a/self"]] {
        let (status, out, err) = run([..here, ..args])
        assert_eq((status, err), (code, ""), msg=out)
        assert_true(
          @json.parse(out) is { "faults": [{ "fix": String(fix), .. }], .. } &&
          fix != "",
        )
        assert_false(out.contains(token))
      }
      assert_eq(answered([..here, "db", "export"]), before)
    }
  })
}

///|
/// Independently encoded with OpenSSL AES-CBC and Python hmac.digest.
/// The fixture uses zero bytes for both key halves, IV bytes 0 through 15.
let old_backup : String =
  #|{"kind":"dockhand.backup","version":1,"sealed":"gAAAAAAAAAAAAAECAwQFBgcICQoLDA0OD_i_AegO2_Xt6mtJDUnqQNATZnrpspn7J3y0hPTLiXKvha5BvS-SBMVsMsiaKu0Or4pEV2KDlqHZQBWDfwyqRbzlObGhFh9qn4tuSm1j_nicwfXyD7uutV7_GX8H55voOPP8Xa4zPEoBvm5f0RnDpXF9j7cwSjxVK-0ptxmd4WuN"}

///|
async test "restore migrates a schema two backup and retries after interruption" {
  with_store(db => {
    let file = db + ".backup"
    @fs.write_text(file, old_backup)
    let (exit, err) = streamed(["verify", "-"], (input, out) => {
      input.write(@utf8.encode(old_backup))
      input.close()
      let report = @json.parse(next_line(out))
      out.close()
      assert_eq(report, {
        "verified": true,
        "schema": 2,
        "duties": "proxy",
        "cursor": "9",
        "revision": "4",
      })
    })
    assert_eq((exit, err), (0, ""))
    let here = ["--db", db]
    let restore = [..here, "restore", file, "--host", "net-a/self"]
    let confirm = reviewed_command(restore)
    let id = confirm.last().unwrap()
    let store = @db.open(db, migrations=@core.migrations)
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute(
        "CREATE TRIGGER interrupt_restore BEFORE INSERT ON audit WHEN NEW.outcome='answered' BEGIN SELECT RAISE(ABORT,'interrupted'); END",
        [],
      )
    })
    |> ignore
    assert_eq(ran(confirm).0, 3)
    assert_true(
      answered([..here, "db", "export"])
      is {
        "tables": {
          "management": [],
          "rollbacks": [],
          "plans": [{ "used": Null, .. }],
          ..
        },
        "cursor": "0",
        ..
      },
    )
    store.write(dry_run=false, tx => {
      tx.execute("DROP TRIGGER interrupt_restore", [])
    })
    |> ignore
    let result = answered(confirm)
    assert_eq(field(result, "rollback"), id)
    assert_true(
      result is { "after": { "duties": "proxy", "revision": 1, .. }, .. },
    )
    assert_true(
      answered([..here, "changes", "--since", "0"])
      is {
        "cursor": "1",
        "changes": [
          {
            "kind": "management",
            "to": { "duties": "proxy", "revision": 1, .. },
            ..
          },
        ],
        ..
      },
    )
    @fs.write_text(
      file,
      answered([..here, "backup", "--rollback", id]).stringify(),
    )
    assert_true(
      answered(reviewed_command(restore))
      is { "after": { "duties": "", "revision": 2, .. }, .. },
    )
  })
}

///|
async test "wrong and unavailable backup keys reveal no provider data and leave no store" {
  let root = @fs.tmpdir(prefix="dockhand-key-")
  defer @fs.remove(root, recursive=true)
  let db = root + "/destination"
  let file = root + "/archive"
  @fs.write_text(file, old_backup)
  let (argv, env) = fixture(root, [
    "--db", db, "restore", file, "--host", "net-a/self",
  ])
  let exe = binary()
  for
    (key, status, code) in [
      ("B".repeat(42) + "A=", "0", 14),
      ("synthetic-secret-output", "0", 23),
      ("A".repeat(43) + "=", "1", 23),
    ] {
    env["TEST_KEY"] = key
    env["TEST_STATUS"] = status
    env["DOCKHAND_BACKUP_KEY"] = "A".repeat(43) + "="
    let result = @process.run(
      exe,
      argv,
      inherit_env=false,
      extra_env=env,
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    assert_eq((result.exit_code, result.stderr_text()), (code, ""))
    let out = result.stdout_text()
    assert_false(out.contains(key) || out.contains("synthetic-secret"))
    assert_true(
      @json.parse(out) is { "faults": [{ "fix": String(fix), .. }], .. } &&
      fix.contains("optokens"),
    )
    assert_false(@fs.exists(db))
  }
}

///|
async test "concurrent enrollment and backup preserve one revision and cursor" {
  with_store(db => {
    let exe = binary()
    let here = ["--db", db]
    async fn checked(args : Array[String]) -> Json {
      let (code, out, err) = run([..here, ..args], exe~)
      assert_eq((code, err), (0, ""), msg=out)
      @json.parse(out)
    }
    for i, duties in ["dev", "rex", "relay"] {
      let next = (i + 1).to_string()
      @async.with_task_group(group => {
        group.spawn_bg(() => {
          assert_true(
            checked([
              "enroll",
              "net-a/self",
              "--duties",
              duties,
              "--if-revision",
              i.to_string(),
              "--reason",
              "setup",
            ])
            is { "changed": True, .. },
          )
        })
        for n in 0..<3 {
          group.spawn_bg(() => {
            let file = db + n.to_string()
            @fs.write_text(file, checked(["backup"]).stringify())
            let report = checked(["verify", file])
            let rev = field(report, "revision")
            assert_true(rev == i.to_string() || rev == next)
            assert_eq(field(report, "cursor"), rev)
            assert_eq(
              field(report, "duties"),
              if rev == next {
                duties
              } else {
                ["", "dev", "rex"][i]
              },
            )
          })
        }
      })
    }
  })
}

///|
async test "cross machine restore requires current self and preserves destination grants" {
  with_store(db => {
    let source = @db.open(db, migrations=@core.migrations)
    defer source.close()
    source.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO management VALUES ('old/a','relay',8), ('old/b','dev',9)",
        [],
      )
    })
    |> ignore
    let backup = ["--db", db, "backup"]
    assert_eq(ran(backup).0, 2)
    assert_eq(ran([..backup, "--host", "old/absent"]).0, 2)
    let archive = answered([..backup, "--host", "old/b"])
    let file = db + ".archive"
    @fs.write_text(file, archive.stringify())
    let dest = ["--db", db + ".new"]
    let operators = [..dest, "operator", "list"]
    answered(
      [
        ..dest, "operator", "issue", "--operator", "example", "--role", "user", "--host",
        "net-a/self", "--duties", "dev",
      ],
    )
    |> ignore
    let before = answered(operators)
    let restore = [..dest, "restore", file, "--host"]
    assert_eq(ran([..restore, "old/b"]).0, 28)
    let plan = reviewed_command([..restore, "net-a/self"])
    let root = @fs.tmpdir(prefix="dockhand-logged-out-")
    defer @fs.remove(root, recursive=true)
    let (args, env) = fixture(root, plan)
    env["TRUEFIT_FAULT"] = "logged-out"
    let refused = @process.run(
      binary(),
      args,
      inherit_env=false,
      extra_env=env,
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    assert_eq(refused.exit_code, 28)
    assert_true(
      answered(plan) is { "after": { "duties": "dev", "revision": 1, .. }, .. },
    )
    assert_eq(answered(operators), before)
    let restored = answered([..dest, "db", "export"])
    assert_false(restored.stringify().contains("old/"))
    assert_true(
      restored
      is {
        "tables": {
          "management": [{ "host": "net-a/self", "duties": "dev", .. }],
          ..
        },
        ..
      },
    )
  })
}
