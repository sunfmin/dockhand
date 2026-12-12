///|
fn args_of(line : String) -> Array[String] {
  line.split(" ").drop(1).map(word => word.to_owned()).collect()
}

///|
async fn reviewed_command(args : Array[String]) -> Array[String] {
  let plan = answered(args)
  let id = field(plan, "plan_id")
  assert_true(
    id != "" && field(plan, "confirm").has_suffix("--confirm \{id}"),
    msg=plan.stringify(),
  )
  [..args, "--confirm", id]
}

///|
async test "enroll and undo compare revisions and expire on both transports" {
  with_served(s => {
    let remote = ["--server", s.url, ..s.access]
    let host = "net-a/self"
    let action = [
      "enroll", host, "--duties", "rex,dev,relay,proxy", "--reason", "setup",
    ]
    for via in [s.here, remote] {
      let args = [..via, ..action]
      let before = answered([..s.here, "db", "export"])
      let preview = answered([..args, "--dry-run"])
      assert_eq(before, answered([..s.here, "db", "export"]))
      assert_true(
        preview
        is {
          "changed": True,
          "after": { "duties": "dev,relay,proxy,rex", .. },
          ..
        },
      )
      let expired = reviewed_command(args)
      let store = @db.open(s.here[1], migrations=@core.migrations)
      store.write(dry_run=false, tx => {
        tx.execute("UPDATE plans SET expires=0", [])
      })
      |> ignore
      store.close()
      assert_eq(ran(expired).0, 31)
      let competing = reviewed_command(args)
      let confirm = reviewed_command(args)
      assert_true(
        answered([..via, "inspect", host])
        is { "nodes": [{ "managed": False, .. }], .. },
      )
      let result = answered(confirm)
      assert_eq(result, preview)
      assert_eq(ran(confirm).0, 30)
      assert_eq(ran(competing).0, 32)
      assert_true(answered(args) is { "changed": False, .. })
      guard result is { "undo": [String(line)], .. } else { fail("no undo") }
      let undo = [..via, ..args_of(line)]
      assert_true(
        answered(undo) is { "after": { "duties": "", .. }, "changed": True, .. },
      )
      assert_true(answered(undo) is { "changed": False, .. })
      assert_eq(ran(competing).0, 32)
      let again = answered(reviewed_command(args))
      assert_eq(ran(undo).0, 32)
      guard again is { "undo": [String(next)], .. } else {
        fail("no second undo")
      }
      assert_true(answered([..via, ..args_of(next)]) is { "changed": True, .. })
    }
    let store = @db.open(s.here[1], migrations=@core.migrations)
    defer store.close()
    let rows = @operators.audited(store)
    for name in ["local", "op1"] {
      assert_true(
        rows.any(row => {
          row.who == name &&
          row.at > 0L &&
          (@json.parse(row.request) catch { _ => Json::null() })
          is {
            "management": "net-a/self",
            "reason": "setup",
            "before": { "duties": "", .. },
            "after": { "duties": "dev,relay,proxy,rex", .. },
            "verification": "read back",
            "undo": [String(_)],
            ..
          }
        }),
      )
    }
    store.write(dry_run=false, tx => {
      tx.execute(
        "CREATE TRIGGER stop_audit BEFORE INSERT ON audit BEGIN SELECT RAISE(ABORT, 'interrupted'); END",
        [],
      )
    })
    |> ignore
    assert_eq(ran([..s.here, ..action, "--if-revision", "8"]).0, 3)
    assert_true(
      answered([..remote, "inspect", host])
      is { "nodes": [{ "managed": False, .. }], .. },
    )
  })
}

///|
async test "grants restrict host duties and environment and revocation ends a pending plan" {
  with_served(s => {
    let owner = ["--server", s.url, ..s.access]
    let host = "net-a/self"
    let grant = ["operator", "issue", "--host", host, "--duties", "dev,rex"]
    let issue = [..grant, "--role", "admin", "--operator", "ops"]
    let token = field(answered([..owner, ..issue]), "token")
    let admin = ["--server", s.url, "@credential", token]
    let user = [
      "--server",
      s.url,
      "@credential",
      field(
        answered([..s.here, ..grant, "--role", "user", "--operator", "ana"]),
        "token",
      ),
    ]
    let enroll = ["enroll", host, "--reason", "setup", "--duties", "dev,rex"]
    let clear = ["unenroll", host, "--reason", "retire"]
    let plan = reviewed_command([..admin, ..enroll])
    assert_eq(ran([..owner, ..enroll, "--confirm", plan.last().unwrap()]).0, 29)
    assert_true(answered(plan) is { "changed": True, .. })
    assert_true(
      answered([..admin, "inspect", host])
      is { "nodes": [{ "managed": True, .. }], .. },
    )
    assert_eq(answered([..user, "environment", "ana"]), {
      "environment": "ana",
      "dev": true,
      "rex": true,
    })
    for
      args in [
        ["environment", "ops"],
        ["ls"],
        ["inspect", host],
        clear,
        issue,
        ["job", "resume", "1"],
      ] {
      assert_eq(ran([..user, ..args]).0, 28)
    }
    for
      args in [
        ["db", "export"],
        issue,
        ["job", "resume", "1"],
        ["inspect", "net-a/peer"],
        ["enroll", host, "--reason", "setup", "--duties", "proxy"],
      ] {
      assert_eq(ran([..admin, ..args]).0, 28)
    }
    assert_eq(
      ran(
        [
          ..owner, "enroll", "net-a/peer", "--duties", "dev", "--reason", "setup",
        ],
      ).0,
      28,
    )
    let pending = reviewed_command([..admin, ..clear])
    let revoke = [..owner, "operator", "revoke", "--operator", "ops"]
    assert_true(answered(reviewed_command(revoke)) is { "changed": True, .. })
    assert_eq(ran(pending).0, 23)
    let fresh = field(answered([..s.here, ..issue]), "token")
    assert_eq(
      ran(
        [
          "--server",
          s.url,
          "@credential",
          fresh,
          ..clear,
          "--confirm",
          pending.last().unwrap(),
        ],
      ).0,
      29,
    )
    let replace = [
      ..owner, "enroll", host, "--duties", "relay", "--reason", "maintenance",
    ]
    answered(reviewed_command(replace)) |> ignore
    assert_eq(ran(["--server", s.url, "@credential", fresh, ..clear]).0, 28)
    assert_eq(answered([..user, "environment", "ana"]), {
      "environment": "ana",
      "dev": false,
      "rex": false,
    })
    let removed = answered(reviewed_command([..owner, ..clear]))
    guard removed is { "undo": [String(undo)], .. } else {
      fail("missing restore")
    }
    assert_true(
      answered([..owner, ..args_of(undo)])
      is { "after": { "duties": "relay", .. }, .. },
    )
    let dump = answered([..s.here, "db", "export"]).stringify()
    for secret in [token, fresh, user[3], s.access[1]] {
      assert_false(dump.contains(secret))
    }
  })
}

///|
async test "identity headers cannot replace peer checks and requests cannot run arbitrary commands" {
  with_served(s => {
    let token = field(
      answered(
        [
          ..s.here,
          "operator",
          "issue",
          "--operator",
          "peer",
          "--role",
          "owner",
          "--peer",
          "net-a/peer",
        ],
      ),
      "token",
    )
    let forged : Map[@http.CaseInsensitiveString, String] = {
      "Authorization": "Bearer \{token}",
      "X-Forwarded-For": "100.64.0.2",
      "Tailscale-User-Login": "op1",
    }
    let (head, _) = @http.post_json(
      s.url + "/ls",
      ToJson::to_json(@core.Request::Inventory(host=None)),
      headers=forged,
    )
    assert_eq(head.code, 401)
    let headers : Map[@http.CaseInsensitiveString, String] = {
      "Authorization": "Bearer \{s.access[1]}",
    }
    for
      (name, value) in [
        ("caller", "local"),
        ("role", "owner"),
        ("pairing_code", "sensitive-sample"),
        ("exec", "id"),
        ("restart", "rex"),
      ] {
      let request : Map[String, Json] = {
        "kind": "dockhand.request",
        "version": 1,
        "command": "enroll",
        "host": "net-a/self",
        "reason": "setup",
        "duties": "dev",
      }
      request[name] = Json::string(value)
      let (head, body) = @http.post_json(
        s.url + "/enroll",
        Json::object(request),
        headers~,
      )
      assert_eq((head.code, fault_code(body.json())), (400, "unknown_field"))
    }
    assert_eq(
      ran(
        [
          ..s.here,
          "enroll",
          "net-a/self",
          "--duties",
          "dev,cmd",
          "--reason",
          "setup",
        ],
      ).0,
      2,
    )
    assert_eq(
      ran(
        [
          ..s.here,
          "enroll",
          "net-a/self",
          "--duties",
          "dev",
          "--reason",
          "sensitive-sample",
        ],
      ).0,
      2,
    )
    assert_eq(
      ran(
        [
          ..s.here,
          "operator",
          "issue",
          "--role",
          "owner",
          "--operator",
          "bad",
          "--contact",
          token,
        ],
      ).0,
      2,
    )
    for cmd in ["restart", "exec", "sudo"] {
      assert_eq(ran([..s.here, cmd, "rex"]).0, 2)
      let (head, _) = @http.post_json(
        s.url + "/doctor",
        {
          "kind": "dockhand.request",
          "version": 1,
          "command": Json::string(cmd),
        },
        headers~,
      )
      assert_eq(head.code, 400)
    }
    let dump = answered([..s.here, "db", "export"]).stringify()
    assert_false(dump.contains(token) || dump.contains("sensitive-sample"))
  })
}

///|
async test "revoking a live credential closes its changes stream" {
  with_served(s => {
    let token = credential(s.here[1], "reader", "viewer")
    let cmd = ["--server", s.url, "@credential", token, "changes", "--follow"]
    let (code, _) = streamed(cmd, (feed, out) => {
      feed.close()
      let revoke = reviewed_command(
        [..s.here, "operator", "revoke", "--operator", "reader"],
      )
      @async.with_timeout(5000, () => {
        while !next_line(out).contains("\"operator\":\"reader\"") {
          continue
        }
        answered(revoke) |> ignore
        assert_eq(fault_code(@json.parse(next_line(out))), "bad_credential")
      })
      out.close()
    })
    assert_eq(code, 23)
  })
}

///|
async test "concurrent enrollment against one inspected revision allows one change" {
  with_store(db => {
    let exe = binary()
    let codes = []
    @async.with_task_group(group => {
      for duty in ["dev", "rex"] {
        group.spawn_bg(() => {
          let (code, _, _) = run(
            [
              "--db", db, "enroll", "net-a/self", "--reason", "setup", "--duties",
              duty, "--if-revision", "0",
            ],
            exe~,
          )
          codes.push(code)
        })
      }
    })
    codes.sort()
    assert_eq(codes, [0, 32])
    assert_true(
      answered(["--db", db, "changes"])
      is { "changes": [{ "kind": "management", .. }], "cursor": "1", .. },
    )
  })
}
