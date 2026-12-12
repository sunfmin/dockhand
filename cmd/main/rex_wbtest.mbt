///|
async fn rex_tools(root : String) -> Unit {
  let fake = @fs.read_text("tests/fake/rex")
  for name in ["rex", "launchctl", "systemctl", "ps", "lsof"] {
    @fs.write_text(root + "/" + name, fake, permission=0o700)
  }
}

///|
async fn rex_fixture(
  body : async (String, String, Map[String, String]) -> Unit,
) -> Unit {
  service_fixture("Darwin", (exe, root, env) => {
    rex_tools(root)
    env["REX_SERVER"] = "private"
    body(exe, root, env)
  })
}

///|
async fn apply_rex(
  exe : String,
  env : Map[String, String],
  args : Array[String],
  code~ : Int32 = 0,
) -> Json {
  let plan = invoke(exe, env, ["rex", ..args])
  let id = field(plan, "plan_id")
  assert_true(id != "", msg=plan.stringify())
  invoke(exe, env, ["rex", ..args, "--confirm", id], code~)
}

///|
async test "Rex inspection binds the socket and ignores an unrelated namesake" {
  rex_fixture((exe, root, env) => {
    @fs.write_text(root + "/pid", "41 1.0\n")
    @fs.write_text(root + "/work", "")
    let seen = invoke(exe, env, ["rex", "inspect"])
    assert_true(
      seen
      is {
        "pid": 41,
        "socket": "verified",
        "sessions": ["session:abc"],
        "programs": [{ "pid": 42, .. }],
        "connections": 1,
        "pairing": "ready",
        "log_levels": ["error"],
        ..
      },
      msg=seen.stringify(),
    )
    assert_false(seen.stringify().contains("private"))
    @fs.write_text(root + "/stolen", "")
    let refusal = invoke(exe, env, ["rex", "restart", "--force"], code=18)
    assert_true(field(refusal, "error").contains("PID"))
    assert_false(@fs.exists(root + "/writes"))
  })
}

///|
async test "Rex protects live work and binds a forced restart to one reviewed instance" {
  rex_fixture((exe, root, env) => {
    let preview = invoke(exe, env, ["rex", "install", "--dry-run"])
    assert_true(
      preview is { "changed": True, "undo": Null, .. },
      msg=preview.stringify(),
    )
    assert_false(@fs.exists(root + "/writes"))
    let installed = apply_rex(exe, env, ["install"])
    assert_eq(field(installed, "result"), "verified")
    assert_true(
      invoke(exe, env, ["rex", "install"]) is { "changed": False, .. },
    )
    @fs.write_text(root + "/work", "")
    let waiting = invoke(exe, env, ["rex", "restart"])
    assert_true(
      waiting is { "changed": False, "result": "waiting", .. },
      msg=waiting.stringify(),
    )
    let args = ["rex", "restart", "--force"]
    let plan = invoke(exe, env, args)
    @fs.write_text(root + "/ps", "#!/bin/sh\nexit 1\n")
    let refused = invoke(exe, env, args, code=18)
    assert_true(field(refused, "error").contains("work"))
    @fs.write_text(root + "/ps", @fs.read_text("tests/fake/rex"))
    let confirm = [..args, "--confirm", field(plan, "plan_id")]
    @fs.write_text(root + "/pid", "82 1.0\n")
    invoke(exe, env, confirm, code=32) |> ignore
    assert_eq(@fs.read_text(root + "/writes"), "start\n")
    let view = invoke(exe, env, ["rex", "inspect"])
    let dir = root +
      "/Library/Application Support/rex/servers/" +
      field(view, "endpoint_hash")
    @fs.mkdir(dir + "/snapshot", recursive=true)
    @fs.write_text(dir + "/snapshot/data", "saved")
    let next = invoke(exe, env, args)
    let id = field(next, "plan_id")
    let once = [..args, "--confirm", id]
    let result = invoke(exe, env, once)
    assert_true(
      result
      is {
        "sessions_restored": True,
        "tasks_resumed": Null,
        "after": { "network": "running", "manager_pid": 103, "pid": 103, .. },
        ..
      },
      msg=result.stringify(),
    )
    assert_eq(
      @fs.read_text(dir + "/dockhand-" + id + "/snapshot/data"),
      "saved",
    )
    invoke(exe, env, once, code=30) |> ignore
    assert_eq(@fs.read_text(root + "/writes"), "start\nstop 82\nstart\n")
  })
}

///|
async test "Rex hands login to the owner and repairs disabled networking" {
  rex_fixture((exe, root, env) => {
    apply_rex(exe, env, ["install"]) |> ignore
    @fs.write_text(root + "/network", "needs_login\n")
    let ls = invoke(exe, env, ["rex", "ls"])
    assert_true(
      ls
      is {
        "instances": [
          { "network": "login_required", "pairing": "unavailable", .. },
        ],
        ..
      },
    )
    assert_false(ls.stringify().contains("private"))
    invoke(exe, env, ["rex", "repair", "--force"], code=18) |> ignore
    assert_eq(@fs.read_text(root + "/writes"), "start\n")
    @fs.write_text(root + "/network", "disabled\n")
    let fixed = apply_rex(exe, env, ["repair"])
    assert_true(fixed is { "after": { "pairing": "ready", .. }, .. })
    assert_true(invoke(exe, env, ["rex", "repair"]) is { "changed": False, .. })
  })
}

///|
async test "Rex rolls back a failed upgrade and leaves a socket winner untouched" {
  rex_fixture((exe, root, env) => {
    let installed = apply_rex(exe, env, ["install"])
    let path = root + "/rex"
    @fs.write_text(
      path,
      @fs.read_text(path).replace(old="build=1.0", new="build=2.0"),
    )
    @fs.write_text(root + "/fail", "")
    let failure = apply_rex(exe, env, ["upgrade"], code=18)
    assert_true(
      field(failure, "error").contains("rolled_back"),
      msg=failure.stringify(),
    )
    let back = invoke(exe, env, ["rex", "inspect"])
    assert_eq(field(back, "pin"), field(installed, "pin"))
    assert_eq(field(back, "version"), "1.0")
    @fs.write_text(root + "/drift", "")
    let drift = apply_rex(exe, env, ["upgrade"], code=18)
    assert_true(field(drift, "error").contains("rolled_back"))
    assert_eq(field(invoke(exe, env, ["rex", "inspect"]), "version"), "1.0")
    let upgrade = apply_rex(exe, env, ["upgrade"])
    assert_true(upgrade is { "after": { "version": "2.0", .. }, .. })
    @fs.write_text(root + "/race", "")
    let race = apply_rex(exe, env, ["restart"], code=18)
    assert_true(field(race, "error").contains("incomplete"))
    assert_eq(@fs.read_text(root + "/pid"), "91 1.0\n")
    assert_true(field(invoke(exe, env, ["rex", "inspect"]), "pending") != "")
    for name in ["pid", "race", "stolen"] {
      @fs.remove(root + "/" + name)
    }
    let recovered = apply_rex(exe, env, ["repair"])
    assert_true(
      recovered
      is { "after": { "version": "2.0", "network": "running", .. }, .. },
    )
    assert_eq(field(invoke(exe, env, ["rex", "inspect"]), "pending"), "")
  })
}

///|
async test "Rex adopts only a matching desktop agent and keeps its original plist" {
  rex_fixture((exe, root, env) => {
    @fs.write_text(root + "/pid", "41 1.0\n")
    let view = invoke(exe, env, ["rex", "inspect"])
    let hash = field(view, "endpoint_hash")
    @fs.write_text(root + "/native", hash)
    invoke(exe, env, ["rex", "install"], code=18) |> ignore
    let dir = root + "/Library/Application Support/rex/servers/" + hash
    @fs.mkdir(dir, recursive=true)
    let native = dir + "/com.superlogical.rex.server." + hash + ".plist"
    @fs.write_text(native, "private")
    let result = apply_rex(exe, env, ["install"])
    assert_true(
      result
      is {
        "after": { "manager": "org.dockhand.rex", "pairing": "ready", .. },
        ..
      },
      msg=result.stringify(),
    )
    assert_eq(@fs.read_text(native), "private")
    assert_false(
      invoke(exe, env, ["db", "export"]).stringify().contains("private"),
    )
  })
}

///|
async test "Rex uses the serving account's systemd user manager on Linux" {
  rex_fixture((exe, root, env) => {
    @fs.write_text(root + "/os", "Linux")
    for verb in ["install", "restart"] {
      let verified = apply_rex(exe, env, [verb])
      assert_true(
        verified
        is {
          "result": "verified",
          "after": { "manager": "org.dockhand.rex", .. },
          ..
        },
      )
    }
  })
}

///|
async test "the serving owner alone can confirm a Rex plan and key requests are refused" {
  with_store(db => {
    served(
      ["--db", db],
      s => {
        let args = ["--server", s.url, ..s.access, "rex"]
        let plan = reviewed_command([..args, "install"])
        let second = credential(db, "second", "owner")
        assert_eq(
          ran([
            "--server",
            s.url,
            "@credential",
            second,
            "rex",
            "install",
            "--confirm",
            plan.last().unwrap(),
          ]).0,
          29,
        )
        assert_true(answered(plan) is { "result": "verified", .. })
        assert_true(
          answered([..args, "inspect"])
          is { "network": "running", "unit": True, .. },
        )
        let (response, body) = @http.post_json(
          s.url + "/rex/inspect",
          {
            "command": "rex",
            "verb": "inspect",
            "kind": "dockhand.request",
            "version": ToJson::to_json(@core.VERSION),
            "auth_key": "private",
          },
          headers={ "Authorization": "Bearer \{s.access[1]}" },
        )
        assert_eq(response.code, 400)
        assert_eq(fault_code(body.json()), "unknown_field")
        assert_false(
          answered([..s.here, "db", "export"]).stringify().contains("private"),
        )
      },
      setup=rex_tools,
    )
  })
}

///|
async test "adding Rex to schema six preserves network transfer reservations" {
  with_store(db => {
    let prior = @db.open(db, migrations=@core.migrations[:6].to_owned())
    prior.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO transfers VALUES('reserved','net-a/peer',100,'running')",
        [],
      )
    })
    |> ignore
    prior.close()
    let here = ["--db", db]
    assert_true(
      answered([..here, "rex", "ls"]) is { "pin": "", "pending": "", .. },
    )
    assert_true(
      answered([..here, "db", "export"])
      is {
        "version": 13,
        "tables": {
          "rex": [],
          "transfers": [{ "request_key": "reserved", "state": "running", .. }],
          ..
        },
        ..
      },
    )
  })
}
