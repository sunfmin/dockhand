///|
async test "report keeps a timed reason for missing collectors without creating a store" {
  let root = @tempdir.make("dockhand-report-")
  defer @fs.remove(root, recursive=true)
  let db = root + "/missing"
  let data = invoke(binary(), { "HOME": root, "PATH": root }, [
    "--db", db, "report",
  ])
  assert_true(
    data
    is {
      "kind": "dockhand.report",
      "version": 1,
      "cpu": { "reason": "unavailable", "at_ms": Number(time, ..), .. },
      "recovery": { "reason": "no_current_store", .. },
      "network": { "tailscale": "unavailable", .. },
      ..
    } &&
    time > 0,
  )
  assert_false(@fs.exists(db))
  let older = @core.migrations[:8].to_owned()
  @db.open(db, migrations=older).close()
  let read = invoke(binary(), { "HOME": root, "PATH": root }, [
    "--db", db, "report",
  ])
  assert_true(read is { "accounts": { "reason": "no_current_store", .. }, .. })
  // A migration would now fail as a newer schema.
  @db.open(db, migrations=older).close()
}

///|
async fn vitals(root : String) -> Unit {
  let fake = @fs.read_text("tests/fake/vitals")
  for
    tool in [
      "hostvitals", "df", "cat", "ps", "sqlite3", "tccutil", "sysctl", "sw_vers",
    ] {
    @fs.write_text(root + "/" + tool, fake, permission=0o700)
  }
}

///|
async test "report projects Mac samples and Rex activity without raw process or network fields" {
  rex_fixture((exe, root, env) => {
    @fs.write_text(root + "/pid", "77 1.0\n")
    @fs.write_text(root + "/work", "")
    let ps = @fs.read_text(root + "/ps")
    vitals(root)
    @fs.write_text(root + "/ps", ps)
    let data = invoke(exe, env, ["report"])
    assert_false(data.stringify().contains("private"))
    assert_true(
      data
      is {
        "cpu": { "busy_percent": 75, .. },
        "pressure": "warn",
        "memory": { "free_percent": 12, .. },
        "disk": { "available_bytes": 409600, .. },
        "users": [
          {
            "uid": 603,
            "processes": 2,
            "resident_bytes": 384,
            "cpu_percent": 120,
            "unmeasured_cpu": 1,
            "agents": { "codex": 1, .. },
            ..
          },
        ],
        "rex": {
          "sessions": 1,
          "connections": 1,
          "programs": 1,
          "busy": True,
          ..
        },
        "permissions": { "recording": { "reason": "denied", .. }, .. },
        "versions": { "os": "15.1", "rex": "1.0", .. },
        ..
      },
      msg=data.stringify(),
    )
    @fs.write_text(root + "/bad", "")
    let fallback = invoke(exe, env, ["report"])
    assert_true(
      fallback
      is {
        "pressure": "critical",
        "memory": { "free_percent": 42, .. },
        "hostvitals": { "reason": "incomplete", .. },
        "cpu": { "load_1m": 1, .. },
        "users": { "reason": "unavailable", .. },
        ..
      },
    )
  })
}

///|
async test "Linux report preserves network and recovery when an account read or process probe fails" {
  service_fixture("Linux", (exe, root, env) => {
    vitals(root)
    let db = root + "/store"
    let args = ["--db", db, "report"]
    let store = @db.open(db, migrations=@core.migrations)
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE schedule SET failures=3,result='denied' WHERE object='rex'",
        [],
      )
      tx.execute(
        "INSERT INTO incidents(object,action,opened,job,reason) VALUES('rex','status',20,1,'denied'),('tailscale','status',10,2,'offline')",
        [],
      )
      tx.execute("UPDATE incidents SET resolved=12 WHERE object='tailscale'", [])
      tx.execute(
        "INSERT INTO samples(at_ms,node,metric,path,state,sent,lost,source,detail) VALUES(?, 'private','ping','derp','lost',1,1,'sample','private')",
        [Int64(@operators.now() - 1000L)],
      )
      tx.execute(
        "INSERT INTO accounts(name,base,guid,state,pending,revision) VALUES('demo',40300,'private','active','',1)",
        [],
      )
      tx.execute(
        "INSERT INTO development VALUES('demo',2,'{\"templates\":[\"none\"],\"proxy\":false}','{\"templates\":[\"none\"],\"proxy\":false}',?)",
        [
          Text(
            (
              #|{"state":"active","writable":true,"proxy":"off","rows":[{"pin":"codex@1.2","observed":"1.2","step":"ready","login":"authenticated","cached":true,"extra":"private"}]}
            ),
          ),
        ],
      )
    })
    |> ignore
    let data = invoke(exe, env, args)
    assert_false(data.stringify().contains("private"))
    assert_true(
      data
      is {
        "os": "Linux",
        "cpu": { "load_1m": 2.5, "busy_percent": 50, .. },
        "pressure": { "some_avg10_percent": 0.75, .. },
        "memory": { "available_bytes": 262144, "total_bytes": 1048576, .. },
        "agents": { "claude": 2, .. },
        "users": [
          { "uid": 702, .. },
          { "uid": 803, "resident_bytes": 30720, .. },
        ],
        "network": { "tailscale": "running", .. },
        "accounts": [
          {
            "uid": 703,
            "state": "active",
            "tools": {
              "state": "active",
              "rows": [
                { "pin": "codex@1.2", "observed": "1.2", "step": "ready", .. },
              ],
              ..
            },
            ..
          },
        ],
        "history": { "lost": 1, "events": 1, .. },
        "incidents": [{ "resolved": 12, .. }, { "reason": "denied", .. }],
        "recovery": {
          "state": "stopped",
          "checks": [{ "object": "rex", "paused": True, .. }, ..],
          ..
        },
        ..
      },
      msg=data.stringify(),
    )
    @fs.write_text(root + "/bad", "")
    store.write(dry_run=false, tx => {
      tx.execute("UPDATE development SET result='private'", [])
    })
    |> ignore
    let partial = invoke(exe, env, args)
    assert_true(
      partial
      is {
        "users": { "reason": "denied", .. },
        "accounts": { "reason": "store_read", .. },
        "network": { "tailscale": "running", .. },
        "history": { "events": 1, .. },
        ..
      },
    )
    assert_false(partial.stringify().contains("private"))
  })
}

///|
async test "served report limits UID details to the owner and requires authentication" {
  with_store(db => {
    served(["--db", db], setup=vitals, s => {
      let remote = ["--server", s.url]
      let (code, refusal) = ran([..remote, "report"])
      assert_eq((code, fault_code(refusal)), (21, "no_credential"))
      assert_true(
        refusal is { "faults": [{ "fix": String(line), .. }], .. } && line != "",
      )
      let store = @db.open(db, migrations=@core.migrations)
      defer store.close()
      store.write(dry_run=false, tx => {
        tx.execute(
          "INSERT INTO accounts(name,base,guid,state,pending,revision) VALUES('demo',40300,'private','active','',1)",
          [],
        )
      })
      |> ignore
      let owner = answered([..remote, ..s.access, "report"])
      assert_true(
        owner
        is {
          "scope": "owner",
          "accounts": [
            { "uid": 703, "tools": { "reason": "no_attempt", .. }, .. },
          ],
          "users": [{ "uid": 702, .. }, { "uid": 803, .. }],
          ..
        },
      )
      let viewer = credential(db, "reader", "viewer")
      let data = answered([..remote, "@credential", viewer, "report"])
      assert_true(
        data
        is {
          "kind": "dockhand.report",
          "version": 1,
          "scope": "aggregate",
          "users": { "count": 2, "processes": 3, .. },
          "accounts": { "count": 1, "active": 1, .. },
          "agents": { "claude": 2, .. },
          "network": { "rex": "running", .. },
          "history": { "reason": "no_recent_samples", .. },
          ..
        },
        msg=data.stringify(),
      )
      for
        secret in [
          "private", "uid", "login", viewer, "/Users/", "endpoint", "session:", "auth_url",
          "192.0.2.",
        ] {
        assert_false(data.stringify().contains(secret))
      }
    })
  })
}

///|
async test "report uses the relay host checks and does not expose the site or probe a provider" {
  service_fixture("Linux", (exe, root, env) => {
    host_tools(root)
    vitals(root)
    let db = root + "/store"
    init_site(exe, env, ["--db", db, ..init_host])
    candidate(root)
    let data = invoke(exe, env, ["--db", db, "report"])
    assert_true(
      data
      is {
        "relay": {
          "configured": True,
          "identity": "verified",
          "listeners": 1,
          "verified_udp": 1,
          "missing": [],
          ..
        },
        ..
      },
      msg=data.stringify(),
    )
    for secret in ["11.0.0.", "10.0.0.", "41000", "personal"] {
      assert_false(data.stringify().contains(secret))
    }
    @fs.write_text(root + "/busy", "")
    let busy = invoke(exe, env, ["--db", db, "report"])
    assert_true(busy is { "relay": { "verified_udp": 0, .. }, .. })
  })
}

///|
/// Both processes read the same fixture, at different wall clock times.
fn report_without_clock(value : Json) -> Json raise {
  match value {
    Object(fields) => {
      for key in ["at_ms", "start_ms", "end_ms"] {
        if fields.get(key) is Some(at) {
          assert_true(at is Number(n, ..) && n > 0)
          fields[key] = 0
        }
      }
      for _, child in fields {
        report_without_clock(child) |> ignore
      }
    }
    Array(rows) =>
      for child in rows {
        report_without_clock(child) |> ignore
      }
    _ => ()
  }
  value
}

///|
async test "report keeps screen booleans and timed gaps without personal desktop fields" {
  rex_fixture((exe, root, env) => {
    vitals(root)
    @fs.write_text(root + "/tccutil", @fs.read_text("tests/fake/mac"))
    @fs.write_text(root + "/modern", "")
    @fs.write_text(root + "/ScreenCapture", "0 granted\n")
    @fs.write_text(root + "/PostEvent", "2 limited\n")
    let fresh = invoke(exe, env, ["report"])
    assert_true(
      fresh
      is {
        "permissions": {
          "recording": True,
          "control": False,
          "full_disk": Object(_),
          ..
        },
        ..
      },
    )
    @fs.write_text(root + "/ScreenCapture", "0 denied\n")
    @fs.write_text(root + "/PostEvent", "1 denied\n")
    let bad = invoke(exe, env, ["report"])
    assert_true(
      bad
      is {
        "permissions": {
          "recording": { "reason": "invalid", "at_ms": Number(_), .. },
          "control": False,
          ..
        },
        ..
      },
    )
    for key in ["peekaboo", "console", "RFB ", "screensharing.agent"] {
      assert_false(fresh.stringify().contains(key))
    }
  })
}
