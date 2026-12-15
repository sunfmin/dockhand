///|
async test "account removal always requires explicit home retention" {
  let (code, answer) = ran(["user", "remove", "sample"])
  assert_eq(code, 2)
  assert_true(
    answer.stringify().contains("--keep-home"),
    msg=answer.stringify(),
  )
}

///|
async fn account_tools(root : String) -> Unit {
  @fs.mkdir(root + "/shared")
  @fs.write_text(
    root + "/shared/rex",
    @fs.read_text("tests/fake/rex"),
    permission=0o700,
  )
  let fake = @fs.read_text("tests/fake/account")
  for
    name in [
      "uname", "id", "dscl", "ps", "netstat", "stat", "mkdir", "mv", "chown", "plutil",
      "sudo", "uuidgen", "ioreg", "who", "ls", "readlink", "codesign",
    ] {
    @fs.write_text(root + "/" + name, fake, permission=0o700)
  }
}

///|
async fn user_fixture(
  body : async (String, String, Map[String, String]) -> Unit,
) -> Unit {
  service_fixture("Darwin", (exe, root, env) => {
    account_tools(root)
    env["REX_SERVER"] = "private"
    body(exe, root, env)
  })
}

///|
async fn apply_user(
  exe : String,
  env : Map[String, String],
  args : Array[String],
  code~ : Int32 = 0,
) -> Json {
  let plan = invoke(exe, env, ["user", ..args])
  let line = field(plan, "confirm")
  assert_true(line.has_prefix("dockhand user "), msg=plan.stringify())
  invoke(exe, env, args_of(line), code~)
}

///|
async test "user add dry-run checks both Mac UIDs and rejects incomplete process lists" {
  user_fixture((exe, root, env) => {
    let args = ["user", "add", "sample", "--dry-run"]
    let work = root + "/work"
    @fs.write_text(work, "  0  0\n -2 -2\n501 -2\n -2 501\n")
    assert_true(
      invoke(exe, env, args)
      is { "uid": 600, "busy": False, "changed": True, .. },
    )
    for
      rows in [
        "600 -2\n", "-2 600\n", "", "\n", "0\n", "0 0 0\n", "0 0\n-1 0\n", "0 -3\n",
        "-02 0\n", "x -2\n", "-2 x\n",
      ] {
      @fs.write_text(work, rows)
      invoke(exe, env, args, code=18) |> ignore
    }
    @fs.write_text(work, "0 0\n")
    @fs.write_text(root + "/unknown", "")
    invoke(exe, env, args, code=18) |> ignore
    assert_false(@fs.exists(root + "/sample"))
  })
}

///|
async test "standard accounts isolate homes port blocks and Rex across suspension" {
  user_fixture((exe, root, env) => {
    let dry = invoke(exe, env, ["user", "add", "sample", "--dry-run"])
    assert_true(
      dry
      is { "uid": 600, "port_base": 30000, "changed": True, "undo": Null, .. },
    )
    assert_false(@fs.exists(root + "/sample"))
    let first = apply_user(exe, env, ["add", "sample"])
    assert_true(
      first
      is {
        "before": "absent",
        "state": "active",
        "pending": "",
        "target": "active",
        "home": "/Users/sample",
        "port_end": 30099,
        ..
      },
    )
    assert_true(
      invoke(exe, env, ["user", "add", "sample"]) is { "changed": False, .. },
    )
    let second = apply_user(exe, env, ["add", "second"])
    assert_true(
      second
      is {
        "uid": 601,
        "port_base": 30100,
        "rex_socket": "/Users/second/Library/Application Support/rex/server.sock",
        ..
      },
    )
    let home = root + "/Users/sample/"
    assert_eq(@fs.read_text(home + "rex-started"), "30000 30099\n")
    assert_eq(
      @fs.read_text(root + "/Users/second/rex-started"),
      "30100 30199\n",
    )
    assert_true(@fs.read_text(home + ".zshenv").contains("DEV_PORT_BASE=30000"))
    @fs.write_text(home + "work", "preserve")
    let suspended = apply_user(exe, env, ["suspend", "sample"])
    assert_eq(field(suspended, "undo"), "dockhand user resume sample")
    assert_eq(@fs.read_text(root + "/sample/UserShell"), "/usr/bin/false\n")
    assert_true(
      invoke(exe, env, ["user", "suspend", "sample"])
      is { "changed": False, .. },
    )
    let resumed = apply_user(exe, env, ["resume", "sample"])
    assert_eq(field(resumed, "undo"), "dockhand user suspend sample")
    assert_true(
      invoke(exe, env, ["user", "resume", "sample"]) is { "changed": False, .. },
    )
    assert_eq(@fs.read_text(root + "/sample/UserShell"), "/bin/zsh\n")
    assert_eq(@fs.read_text(home + "work"), "preserve")
  })
}

///|
async test "account creation rejects name UID and port collisions and privilege drift" {
  user_fixture((exe, root, env) => {
    let args = ["user", "add", "sample"]
    let plan = invoke(exe, env, args)
    let confirm = args_of(field(plan, "confirm"))
    @fs.write_text(root + "/listening", "30099")
    let conflict = invoke(exe, env, confirm, code=18)
    assert_true(conflict.stringify().contains("port range"))
    @fs.remove(root + "/listening")
    for (other, id) in [("sample", "700"), ("other", "600")] {
      let path = root + "/" + other
      @fs.mkdir(path)
      @fs.write_text(path + "/RecordName", other)
      @fs.write_text(path + "/UniqueID", id)
      invoke(exe, env, confirm, code=18) |> ignore
      assert_false(@fs.exists(path + "/GeneratedUID"))
      @fs.remove(path, recursive=true)
    }
    invoke(exe, env, confirm) |> ignore
    invoke(exe, env, confirm, code=30) |> ignore
    for args in [["sample", "30100"], ["other", "30000"]] {
      invoke(
        exe,
        env,
        ["user", "add", args[0], "--port-base", args[1]],
        code=18,
      )
      |> ignore
    }
    for file in ["admin", "sudoers", "unknown"] {
      @fs.write_text(root + "/" + file, "")
      invoke(exe, env, ["user", "suspend", "sample"], code=18) |> ignore
      @fs.remove(root + "/" + file)
    }
    assert_eq(@fs.read_text(root + "/sample/UserShell"), "/bin/zsh\n")
  })
}

///|
async test "retirement rechecks the suspended identity work and home and repairs after deletion" {
  user_fixture((exe, root, env) => {
    let name = "sample"
    let home = root + "/Users/sample/"
    let add = apply_user(exe, env, ["add", name])
    let remove = ["user", "remove", name, "--keep-home"]
    invoke(exe, env, remove, code=18) |> ignore
    @fs.write_text(home + "last", "only copy")
    for row in ["600 600\n", "-2 600\n", "600 -2\n"] {
      @fs.write_text(root + "/work", row)
      assert_true(
        invoke(exe, env, ["user", "inspect", name]) is { "busy": True, .. },
      )
      invoke(exe, env, ["user", "suspend", name], code=18) |> ignore
    }
    @fs.remove(root + "/work")
    apply_user(exe, env, ["suspend", name]) |> ignore
    let dry = invoke(exe, env, [..remove, "--dry-run"])
    assert_true(
      dry
      is {
        "undo": Null,
        "irreversible": String(warning),
        "target": "removed",
        ..
      } &&
      warning.contains("identity cannot be restored"),
    )
    let plan = invoke(exe, env, remove)
    let confirm = args_of(field(plan, "confirm"))
    for
      (file, drift) in [
        ("work", "0 600\n"),
        ("sample/GeneratedUID", "other"),
        ("sample/UniqueID", "601"),
        ("sample/NFSHomeDirectory", "/Users/other"),
        ("Users/sample/inode", "999999"),
      ] {
      let path = root + "/" + file
      let saved = if @fs.exists(path) {
        Some(@fs.read_text(path))
      } else {
        None
      }
      @fs.write_text(path, drift)
      invoke(exe, env, confirm, code=18) |> ignore
      if saved is Some(text) {
        @fs.write_text(path, text)
      } else {
        @fs.remove(path)
      }
    }
    assert_eq(@fs.read_text(home + "owner"), "600\n")
    assert_true(@fs.exists(root + "/sample"))
    @fs.write_text(root + "/fail-ps-after-chown", "")
    invoke(exe, env, confirm, code=18) |> ignore
    assert_eq(@fs.read_text(home + "owner"), "0\n")
    assert_true(@fs.exists(root + "/sample"))
    @fs.remove(root + "/fail-ps-after-chown")
    @fs.remove(root + "/unknown")
    @fs.write_text(root + "/fail", "")
    apply_user(exe, env, ["remove", name, "--keep-home"], code=18) |> ignore
    assert_false(@fs.exists(root + "/sample"))
    @fs.remove(root + "/fail")
    let recovered = apply_user(exe, env, ["remove", name, "--keep-home"])
    assert_eq(field(recovered, "identity"), field(add, "identity"))
    assert_true(invoke(exe, env, remove) is { "changed": False, .. })
    assert_true(
      invoke(exe, env, ["user", "inspect", name])
      is { "state": "removed", "pending": "", .. },
    )
    assert_eq(@fs.read_text(home + "owner"), "0\n")
    assert_eq(@fs.read_text(home + "last"), "only copy")
    invoke(exe, env, ["user", "add", name], code=18) |> ignore
    invoke(exe, env, ["user", "add", "other", "--port-base", "30000"], code=18)
    |> ignore
  })
}

///|
async test "interrupted provisioning keeps the allocation and resumes only its own identity" {
  user_fixture((exe, root, env) => {
    let add = ["add", "sample", "--port-base", "49000"]
    @fs.write_text(root + "/fail", "")
    apply_user(exe, env, add, code=18) |> ignore
    let seen = invoke(exe, env, ["user", "inspect", "sample"])
    assert_true(seen is { "pending": "add", "state": "absent", "uid": 790, .. })
    @fs.remove(root + "/fail")
    @fs.write_text(root + "/missing", "")
    invoke(exe, env, ["user", ..add], code=18) |> ignore
    assert_eq(invoke(exe, env, ["user", "inspect", "sample"]), seen)
    @fs.remove(root + "/missing")
    let guid = root + "/sample/GeneratedUID"
    @fs.write_text(guid, "foreign")
    invoke(exe, env, ["user", ..add], code=18) |> ignore
    @fs.write_text(guid, field(seen, "identity"))
    @fs.write_text(root + "/bad-socket", "")
    apply_user(exe, env, add, code=18) |> ignore
    assert_eq(@fs.read_text(root + "/sample/UserShell"), "/usr/bin/false\n")
    @fs.remove(root + "/bad-socket")
    let result = apply_user(exe, env, add)
    assert_eq(field(result, "home_id"), field(seen, "home_id"))
    assert_eq(field(result, "identity"), field(seen, "identity"))
    assert_true(
      invoke(exe, env, ["user", "inspect", "sample"])
      is { "pending": "", "state": "active", .. },
    )
  })
}

///|
async test "served account changes require the reviewing owner and a current reservation" {
  with_store(db => {
    served(
      ["--db", db],
      s => {
        let owner = ["--server", s.url, ..s.access]
        let add = ["user", "add", "sample"]
        let plan = reviewed_command([..owner, ..add])
        let second = credential(db, "other", "owner")
        assert_eq(
          ran(
            [
              "--server",
              s.url,
              "@credential",
              second,
              ..add,
              "--confirm",
              plan.last().unwrap(),
            ],
          ).0,
          29,
        )
        for role in ["admin", "user"] {
          let token = field(
            answered(
              [
                ..owner,
                "operator",
                "issue",
                "--operator",
                "delegate-" + role,
                "--role",
                role,
                "--host",
                "net-a/self",
                "--duties",
                "dev,rex",
              ],
            ),
            "token",
          )
          for verb in ["inspect", "add", "resume", "suspend", "remove"] {
            let extra = if verb == "remove" { ["--keep-home"] } else { [] }
            assert_eq(
              ran(
                [
                  "--server",
                  s.url,
                  "@credential",
                  token,
                  "user",
                  verb,
                  "sample",
                  ..extra,
                ],
              ).0,
              28,
            )
          }
        }
        let stale = reviewed_command([..owner, "user", "add", "other"])
        assert_true(answered(plan) is { "target": "active", .. })
        assert_eq(ran(stale).0, 32)
        assert_true(
          answered([..owner, "user", "inspect", "sample"])
          is { "state": "active", .. },
        )
        let grant = answered(
          [
            ..owner, "operator", "issue", "--operator", "sample", "--role", "user",
            "--host", "net-a/self", "--duties", "dev,rex",
          ],
        )
        let view = [
          "--server",
          s.url,
          "@credential",
          field(grant, "token"),
          "environment",
          "sample",
        ]
        answered(
          reviewed_command(
            [
              ..owner, "enroll", "net-a/self", "--duties", "dev,rex", "--reason",
              "setup",
            ],
          ),
        )
        |> ignore
        assert_true(answered(view) is { "dev": True, "rex": True, .. })
        answered(reviewed_command([..owner, "user", "suspend", "sample"]))
        |> ignore
        assert_true(answered(view) is { "dev": False, "rex": False, .. })
        assert_false(
          answered([..s.here, "db", "export"]).stringify().contains(second),
        )
        // Revoke after request authentication, before the in-transaction
        // grant check. A refused confirmation must not reopen login.
        let reopen = reviewed_command([..owner, "user", "resume", "sample"])
        let store = @db.open(db, migrations=@core.migrations)
        defer store.close()
        store.write(dry_run=false, tx => {
          tx.execute(
            (
              #|CREATE TRIGGER revoke_reviewer AFTER UPDATE OF used ON plans BEGIN
              #|UPDATE operator_credentials SET revoked=NEW.used WHERE operator='op1';
              #|END
            ),
            [],
          )
        })
        |> ignore
        assert_eq(ran(reopen).0, 28)
        assert_true(
          answered([
            "--server",
            s.url,
            "@credential",
            second,
            "user",
            "inspect",
            "sample",
          ])
          is { "state": "suspended", "pending": "", .. },
        )
      },
      setup=account_tools,
    )
  })
}

///|
async test "killed account confirmation is repaired once under competing retries" {
  user_fixture((exe, root, env) => {
    let add = ["user", "add", "sample"]
    let plan = invoke(exe, env, add)
    @fs.write_text(root + "/interrupt", "")
    @async.with_task_group(group => {
      let child = @process.spawn(
        group,
        exe,
        args_of(field(plan, "confirm")),
        inherit_env=false,
        extra_env=env,
        stdin=Empty,
        stdout=Discard,
        stderr=Discard,
        accepted_exit_code=_ => true,
      )
      @async.with_timeout(5000, () => {
        while !@fs.exists(root + "/interrupted") {
          @async.sleep(10)
        }
      })
      terminate(child.pid)
      ended(child, "user add") |> ignore
    })
    @fs.remove(root + "/interrupt")
    let next = invoke(exe, env, add)
    let args = args_of(field(next, "confirm"))
    let codes = []
    @async.with_task_group(group => {
      for _ in 0..<3 {
        group.spawn_bg(() => {
          let p = @process.run(
            exe,
            args,
            inherit_env=false,
            extra_env=env,
            stdout=Collect,
            stderr=Collect,
            accepted_exit_code=_ => true,
          )
          codes.push(p.exit_code)
        })
      }
    })
    codes.sort()
    assert_eq(codes, [0, 30, 30])
    assert_true(
      invoke(exe, env, ["user", "inspect", "sample"])
      is { "state": "active", "pending": "", .. },
    )
  })
}

///|
async test "adding accounts preserves relay recovery and UDP leases from schema nine" {
  with_store(db => {
    let previous = @db.open(db, migrations=@core.migrations[:9].to_owned())
    previous.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO udp_leases(uid,node,port,tag,revision) VALUES(600,'rex',4100,'fixture',7)",
        [],
      )
      tx.execute("UPDATE relay SET revision=3,pending='reviewed'", [])
    })
    |> ignore
    previous.close()
    assert_true(
      answered(["--db", db, "db", "export"])
      is {
        "version": 14,
        "tables": {
          "accounts": [],
          "udp_leases": [
            {
              "uid": 600,
              "node": "rex",
              "port": 4100,
              "tag": "fixture",
              "revision": 7,
              ..
            },
          ],
          "relay": [{ "revision": 3, "pending": "reviewed", .. }],
          ..
        },
        ..
      },
    )
  })
}

///|
async test "activation requires trusted shared Rex before reserving a UID or creating a home" {
  user_fixture((exe, root, env) => {
    for tool in ["install", "cp", "ln"] {
      @fs.write_text(
        root + "/" + tool,
        @fs.read_text("tests/fake/account"),
        permission=0o700,
      )
    }
    let add = ["user", "add", "sample"]
    let dry = [..add, "--dry-run"]
    let confirm = args_of(field(invoke(exe, env, add), "confirm"))
    @fs.remove(root + "/verified")
    @fs.write_text(root + "/missing", "")
    @fs.write_text(root + "/rex", "#!/bin/sh\ntouch \"$HOME/executed\"\n")
    @fs.write_text(root + "/private", "")
    for args in [dry, add, confirm] {
      let refusal = invoke(exe, env, args, code=18)
      assert_true(refusal.stringify().contains("/usr/local/bin/rex"))
    }
    assert_false(@fs.exists(root + "/verified"))
    assert_false(@fs.exists(root + "/executed"))
    assert_false(@fs.exists(root + "/install-attempt"))
    @fs.remove(root + "/private")
    @fs.remove(root + "/rex")
    for args in [dry, add, confirm] {
      invoke(exe, env, args, code=18) |> ignore
    }
    @fs.remove(root + "/missing")
    for
      (file, mode) in [
        ("file-mode", "-rw-r--r--"),
        ("file-mode", "-rwx------"),
        ("file-mode", "-rwxrwxr-x"),
        ("file-mode", "drwxr-xr-x"),
        ("dir-mode", "drwxr-x---"),
        ("dir-mode", "drwxrwxr-x"),
        ("dir-mode", "drwxr-xr-x+"),
        ("dir-mode", "lrwxr-xr-x"),
        ("foreign", ""),
        ("unsigned", ""),
      ] {
      @fs.write_text(root + "/" + file, mode)
      invoke(exe, env, confirm, code=18) |> ignore
      @fs.remove(root + "/" + file)
    }
    assert_true(
      invoke(exe, env, ["db", "export"])
      is { "tables": { "accounts": [], .. }, .. },
    )
    assert_false(@fs.exists(root + "/sample"))
    assert_false(@fs.exists(root + "/Users"))
    assert_false(@fs.exists(root + "/starts"))
    assert_false(@fs.read_text(root + "/calls").contains("uuidgen"))
    @fs.write_text(root + "/private", "")
    assert_true(
      invoke(exe, env, confirm) is { "uid": 600, "state": "active", .. },
    )
  })
}

///|
async test "missing Rex blocks resume but leaves inspection retirement and completed verbs available" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let starts = @fs.read_text(root + "/starts")
    @fs.write_text(root + "/missing", "")
    for verb in ["add", "resume"] {
      assert_true(
        invoke(exe, env, ["user", verb, "sample"]) is { "changed": False, .. },
      )
    }
    apply_user(exe, env, ["suspend", "sample"]) |> ignore
    let inspect = ["user", "inspect", "sample"]
    let before = invoke(exe, env, inspect)
    let reopen = ["user", "resume", "sample"]
    invoke(exe, env, [..reopen, "--dry-run"], code=18) |> ignore
    invoke(exe, env, reopen, code=18) |> ignore
    @fs.remove(root + "/missing")
    let confirm = args_of(field(invoke(exe, env, reopen), "confirm"))
    @fs.write_text(root + "/denied", "")
    invoke(exe, env, confirm, code=18) |> ignore
    @fs.remove(root + "/denied")
    @fs.write_text(root + "/missing", "")
    invoke(exe, env, confirm, code=18) |> ignore
    let after = invoke(exe, env, inspect)
    assert_eq(field(after, "identity"), field(before, "identity"))
    assert_true(
      after is { "pending": "", "state": "suspended", "revision": "4", .. },
      msg=after.stringify(),
    )
    assert_eq(@fs.read_text(root + "/sample/UserShell"), "/usr/bin/false\n")
    assert_eq(@fs.read_text(root + "/starts"), starts)
    apply_user(exe, env, ["remove", "sample", "--keep-home"]) |> ignore
  })
}
