///|
async test "migration exports a private snapshot without changing the source" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    @fs.mkdir(home + "/Documents")
    @fs.write_text(home + "/Documents/note.txt", "portable example")
    let args = ["migrate", "export", "sample", "--batch", "move1"]
    let dry = invoke(exe, env, [..args, "--dry-run"])
    assert_true(dry is { "changed": True, "files": 1, .. })
    assert_false(@fs.exists(field(dry, "artifact")))
  })
}

///|
fn move_args(verb : String) -> Array[String] {
  ["migrate", verb, "sample", "--batch", "move1"]
}

///|
async fn move_write(
  exe : String,
  env : Map[String, String],
  args : Array[String],
  code~ : Int32 = 0,
) -> Json {
  let plan = invoke(exe, env, args)
  invoke(exe, env, args_of(field(plan, "confirm")), code~)
}

///|
async test "migration binds a new identity and accepts only a verified login and private Rex before switching" {
  user_fixture((exe, root, src) => {
    let from = apply_user(exe, src, ["add", "sample"])
    let home = root + "/Users/sample"
    @fs.mkdir(home + "/Projects")
    @fs.write_text(home + "/Projects/note", "portable example".repeat(1200))
    @fs.write_text(home + "/.editorconfig", "root = true\n")
    @fs.write_text(home + "/Projects/.env", "private")
    @fs.write_text(home + "/Projects/device-id", "private")
    @fs.mkdir(home + "/.ssh")
    @fs.write_text(home + "/.ssh/id_rsa", "private")
    archive(exe, src, home, "jq", "1.7.1") |> ignore
    let selection = ["apply", "sample", "--template", "base@1"]
    dev_write(exe, src, selection) |> ignore
    let send = move_write(exe, src, move_args("export"))
    assert_true(
      invoke(exe, src, move_args("export")) is { "changed": False, .. },
    )
    let hand = invoke(exe, src, move_args("handoff"))
    assert_eq(field(hand, "sha256"), field(send, "sha256"))
    let file = field(hand, "artifact")
    let data = @fs.read_binary(file)
    assert_false(@utf8.decode_lossy(data).contains("portable example"))
    let prep = [
      ..move_args("prepare"),
      "--sha256",
      field(hand, "sha256"),
      "--port-base",
      "30100",
    ]
    user_fixture((_, dest, dst) => {
      dst["DOCKHAND_DB"] = dest + "/other.db"
      let incoming = dest + "/other.db.move1.home"
      @fs.write_binary(incoming, data)
      @fs.write_text(dest + "/missing", "")
      let blocked = invoke(exe, dst, prep, code=18)
      assert_true(blocked.stringify().contains("/usr/local/bin/rex"))
      assert_false(@fs.exists(dest + "/Users"))
      @fs.remove(dest + "/missing")
      let to = move_write(exe, dst, prep)
      assert_true(to is { "uid": 601, "phase": "prepared", .. })
      assert_not_eq(field(to, "identity"), field(from, "identity"))
      @fs.write_text(dest + "/missing", "")
      assert_true(invoke(exe, dst, prep) is { "changed": False, .. })
      @fs.remove(dest + "/missing")
      let target = dest + "/Users/sample"
      let copy = move_args("import")
      invoke(exe, dst, move_args("switch"), code=18) |> ignore
      let imported = move_write(exe, dst, copy)
      assert_true(imported is { "phase": "imported", "files": 2, .. })
      assert_true(invoke(exe, dst, copy) is { "changed": False, .. })
      assert_eq(
        @fs.read_text(target + "/Projects/note"),
        @fs.read_text(home + "/Projects/note"),
      )
      assert_eq(@fs.read_text(target + "/.editorconfig"), "root = true\n")
      for name in [".ssh", "Projects/.env", "Projects/device-id"] {
        assert_false(@fs.exists(target + "/" + name))
      }
      assert_true(
        @fs.read_text(target + "/.zshenv").contains("DEV_PORT_BASE=30100"),
      )
      assert_true(
        invoke(exe, dst, move_args("compare"))
        is { "home_matches": True, "templates_match": False, .. },
      )
      assert_true(
        imported
        is {
          "selection": { "templates": ["base@1"], .. },
          "pins": [["jq@1.7.1"]],
          ..
        },
      )
      assert_false(@fs.exists(target + "/.dockhand"))
      archive(exe, dst, target, "jq", "1.7.1") |> ignore
      assert_eq(args_of(field(imported, "apply")), ["dev", ..selection])
      dev_write(exe, dst, selection) |> ignore
      assert_true(
        invoke(exe, dst, move_args("compare"))
        is { "templates_match": True, .. },
      )
      let grant = [
        "operator", "issue", "--role", "user", "--operator", "sample", "--host",
        "net-a/self", "--duties", "dev,rex",
      ]
      invoke(exe, dst, grant) |> ignore
      move_write(exe, dst, [
        "enroll", "net-a/self", "--duties", "dev,rex", "--reason", "setup",
      ])
      |> ignore
      let access = ["environment", "sample"]
      assert_true(
        invoke(exe, dst, access) is { "dev": False, "rex": False, .. },
      )
      let verify = move_args("verify")
      invoke(exe, dst, verify, code=18) |> ignore
      @fs.write_text(dest + "/login", "sample console\n")
      invoke(exe, dst, verify, code=18) |> ignore
      for name in ["rex", "lsof"] {
        @fs.write_text(
          target + "/bin/" + name,
          @fs.read_text("tests/fake/rex"),
          permission=0o700,
        )
      }
      @fs.write_text(target + "/pid", "123 1.0\n")
      @fs.write_text(target + "/network", "needs_login\n")
      invoke(exe, dst, verify, code=18) |> ignore
      @fs.remove(target + "/network")
      @fs.remove(dest + "/login")
      invoke(exe, dst, verify, code=18) |> ignore
      @fs.write_text(dest + "/login", "sample console\n")
      assert_true(
        invoke(exe, dst, verify)
        is { "login": "verified", "rex": "verified", .. },
      )
      let switch = move_args("switch")
      let pending = args_of(field(invoke(exe, dst, switch), "confirm"))
      @fs.write_text(target + "/network", "needs_login\n")
      invoke(exe, dst, pending, code=18) |> ignore
      @fs.remove(target + "/network")
      let change = invoke(exe, dst, pending)
      assert_true(invoke(exe, dst, access) is { "dev": True, "rex": True, .. })
      assert_true(change is { "phase": "switched", .. })
      assert_true(invoke(exe, dst, switch) is { "changed": False, .. })
      let undo = args_of(field(change, "undo"))
      @fs.write_text(dest + "/work", "601 601\n")
      invoke(exe, dst, undo, code=18) |> ignore
      @fs.remove(dest + "/work")
      @fs.remove(dest + "/login")
      @fs.remove(target + "/pid")
      let withdrawn = move_write(exe, dst, undo)
      assert_true(
        invoke(exe, dst, access) is { "dev": False, "rex": False, .. },
      )
      assert_true(
        withdrawn is { "state": "suspended", "phase": "imported", .. },
      )
      assert_true(invoke(exe, dst, undo) is { "changed": False, .. })
      assert_eq(@fs.read_text(dest + "/sample/UserShell"), "/usr/bin/false\n")
      assert_true(@fs.exists(target + "/Projects/note"))
    })
    assert_eq(@fs.read_text(root + "/sample/UserShell"), "/bin/zsh\n")
    assert_eq(
      @fs.read_text(home + "/Projects/note"),
      "portable example".repeat(1200),
    )
    assert_eq(
      invoke(exe, src, ["user", "inspect", "sample"])
      is { "state": "active", .. },
      true,
    )
  })
}

///|
async test "migration refuses links sockets secrets and stale snapshots without exporting" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    @fs.mkdir(home + "/Documents")
    let file = home + "/Documents/link"
    let send = move_args("export")
    @fs.symlink(file, target=home + "/.zshenv")
    let error = invoke(exe, env, send, code=18)
    assert_true(error.stringify().contains("dockhand migrate --help"))
    @fs.remove(file)
    @fs.write_text(file, "-----BEGIN PRIVATE KEY-----")
    invoke(exe, env, send, code=18) |> ignore
    @fs.remove(file)
    @async.with_task_group(group => {
      let p = @process.spawn(
        group,
        "/usr/bin/python3",
        [
          "-I", "-S", "-c", "import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind('link'); s.listen(); print('ready',flush=True); sys.stdin.read()",
        ],
        cwd=home + "/Documents",
        inherit_env=false,
        stdin=FeedFromParent,
        stdout=Collect,
        stderr=Discard,
      )
      assert_eq(next_line(p.stdout), "ready")
      invoke(exe, env, send, code=18) |> ignore
      p.stdin.close()
      assert_eq(ended(p, "the socket's holder"), 0)
    })
    @fs.remove(file)
    @fs.write_text(file, "old")
    let plan = invoke(exe, env, send)
    @fs.write_text(file, "new")
    invoke(exe, env, args_of(field(plan, "confirm")), code=32) |> ignore
    @fs.write_text(root + "/no-key", "")
    invoke(exe, env, send, code=18) |> ignore
    let dry = invoke(exe, env, [..send, "--dry-run"])
    assert_false(@fs.exists(field(dry, "artifact")))
  })
}

///|
async test "a corrupt or conflicting move is refused and an interrupted import resumes without overwrites" {
  user_fixture((exe, root, src) => {
    apply_user(exe, src, ["add", "sample"]) |> ignore
    let docs = root + "/Users/sample/Documents"
    @fs.mkdir(docs)
    @fs.write_text(docs + "/a", "first")
    @fs.write_text(docs + "/b", "second")
    let send = move_write(exe, src, move_args("export"))
    let bytes = @fs.read_binary(field(send, "artifact"))
    let prep = [..move_args("prepare"), "--sha256", field(send, "sha256")]
    invoke(exe, src, prep, code=18) |> ignore
    user_fixture((_, dest, dst) => {
      dst["DOCKHAND_DB"] = dest + "/local.db"
      let file = dest + "/local.db.move1.home"
      @fs.write_binary(file, bytes[:bytes.length() - 1])
      invoke(exe, dst, prep, code=18) |> ignore
      @fs.write_binary(file, bytes)
      invoke(
        exe,
        dst,
        [..move_args("prepare"), "--sha256", "a".repeat(64)],
        code=18,
      )
      |> ignore
      @fs.mkdir(dest + "/sample")
      @fs.write_text(dest + "/sample/RecordName", "sample")
      invoke(exe, dst, prep, code=18) |> ignore
      assert_false(@fs.exists(dest + "/sample/GeneratedUID"))
      @fs.remove(dest + "/sample", recursive=true)
      move_write(exe, dst, prep) |> ignore
      let target = dest + "/Users/sample"
      let copy = move_args("import")
      let to = target + "/Documents"
      @fs.write_text(target + "/full", "")
      let err = invoke(exe, dst, copy, code=18)
      assert_true(err.stringify().contains("Insufficient"))
      assert_false(@fs.exists(to))
      @fs.remove(target + "/full")
      @fs.symlink(to, target=docs)
      invoke(exe, dst, copy, code=18) |> ignore
      @fs.remove(to)
      @fs.write_text(target + "/interrupt", "")
      let confirm = args_of(field(invoke(exe, dst, copy), "confirm"))
      @async.with_task_group(group => {
        let child = @process.spawn(
          group,
          exe,
          confirm,
          inherit_env=false,
          extra_env=dst,
          stdin=Empty,
          stdout=Discard,
          stderr=Discard,
          accepted_exit_code=_ => true,
        )
        @async.with_timeout(10000, () => {
          while !@fs.exists(target + "/paused") {
            @async.sleep(10)
          }
        })
        terminate(child.pid)
        ended(child, "the import") |> ignore
      })
      @fs.remove(target + "/interrupt")
      assert_eq(@fs.read_text(to + "/a"), "first")
      assert_false(@fs.exists(to + "/b"))
      @fs.write_text(to + "/a", "local")
      move_write(exe, dst, copy, code=18) |> ignore
      assert_eq(@fs.read_text(to + "/a"), "local")
      @fs.write_text(to + "/a", "first")
      let before = @fs.mtime(to + "/a")
      let again = args_of(field(invoke(exe, dst, copy), "confirm"))
      let codes = []
      @async.with_task_group(group => {
        for _ in 0..<2 {
          group.spawn_bg(() => {
            let child = @process.run(
              exe,
              again,
              inherit_env=false,
              extra_env=dst,
              stdin=Empty,
              stdout=Collect,
              stderr=Collect,
              accepted_exit_code=_ => true,
            )
            codes.push(child.exit_code)
          })
        }
      })
      codes.sort()
      assert_eq(codes, [0, 30])
      assert_true(before == @fs.mtime(to + "/a"))
      assert_eq(@fs.read_text(to + "/b"), "second")
      @fs.write_text(to + "/a", "edited")
      assert_true(
        invoke(exe, dst, move_args("compare")) is { "home_matches": False, .. },
      )
      invoke(exe, dst, move_args("switch"), code=18) |> ignore
      assert_eq(@fs.read_text(docs + "/a"), "first")
    })
  })
}

///|
async test "served migration binds the reviewing owner and keeps the artifact on that machine" {
  with_store(db => {
    served(
      ["--db", db],
      s => {
        let via = ["--server", s.url, ..s.access]
        answered(reviewed_command([..via, "user", "add", "sample"])) |> ignore
        let args = move_args("export")
        let plan = reviewed_command([..via, ..args])
        let viewer = credential(db, "reader", "viewer")
        let other = credential(db, "other", "owner")
        assert_eq(
          ran(
            ["--server", s.url, "@credential", viewer, ..move_args("handoff")],
          ).0,
          28,
        )
        assert_eq(
          ran(
            [
              "--server",
              s.url,
              "@credential",
              other,
              ..args,
              "--confirm",
              plan.last().unwrap(),
            ],
          ).0,
          29,
        )
        let done = answered(plan)
        assert_true(done is { "files": 0, "changed": True, .. })
        assert_eq(field(done, "artifact"), @fs.realpath(db) + ".move1.home")
        let hand = answered([..via, ..move_args("handoff")])
        assert_eq(field(hand, "sha256"), field(done, "sha256"))
        assert_true(answered([..via, ..args]) is { "changed": False, .. })
      },
      setup=account_tools,
    )
  })
}

///|
async test "migration schema preserves existing accounts without claiming their homes" {
  with_store(db => {
    let previous = @db.open(db, migrations=@core.migrations[:12].to_owned())
    previous.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO accounts VALUES('sample',30100,'original','1:2','active','',4)",
        [],
      )
    })
    |> ignore
    previous.close()
    assert_true(
      answered(["--db", db, "db", "export"])
      is {
        "version": 14,
        "tables": {
          "accounts": [
            {
              "name": "sample",
              "guid": "original",
              "state": "active",
              "revision": 4,
              "home_id": "1:2",
              "batch": "",
              "checksum": "",
              "phase": "",
              ..
            },
          ],
          ..
        },
        ..
      },
    )
  })
}
