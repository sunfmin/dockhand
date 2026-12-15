///|
async test "development templates are versioned locally and refuse incompatible pins" {
  user_fixture((exe, _, env) => {
    let catalog = invoke(exe, env, ["dev", "catalog"])
    assert_true(
      catalog
      is {
        "templates": {
          "base@1": ["jq@1.7.1"],
          "agent@1": _,
          "web@1": _,
          "go@1": _,
          "rust@1": _,
          "moonbit@1": _,
          ..
        },
        ..
      },
    )
    let request = [
      "dev", "define", "web@2", "--pin", "jq@1.6", "--pin", "node@22.14.0",
    ]
    let dry = invoke(exe, env, [..request, "--dry-run"])
    assert_true(dry is { "changed": True, .. })
    let plan = invoke(exe, env, request)
    let result = invoke(exe, env, args_of(field(plan, "confirm")))
    assert_eq(result, dry)
    assert_true(invoke(exe, env, request) is { "changed": False, .. })
    invoke(exe, env, ["dev", "define", "web@2", "--pin", "jq@1.7"], code=18)
    |> ignore
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let conflict = invoke(
      exe,
      env,
      ["dev", "apply", "sample", "--template", "base@1", "--template", "web@2"],
      code=18,
    )
    assert_true(conflict.stringify().contains("Version conflict"))
  })
}

///|
async fn dev_write(
  exe : String,
  env : Map[String, String],
  args : Array[String],
  code~ : Int32 = 0,
) -> Json {
  let review = invoke(exe, env, ["dev", ..args])
  let line = field(review, "confirm")
  assert_true(line.has_prefix("dockhand dev "), msg=review.stringify())
  invoke(exe, env, args_of(line), code~)
}

///|
async fn archive(
  exe : String,
  env : Map[String, String],
  home : String,
  name : String,
  version : String,
  observed? : String,
  network~ : Bool = false,
) -> (String, String) {
  let p = @process.run(
    "tests/make-package",
    [home, name, observed.unwrap_or(version)],
    stdout=Collect,
    stderr=Collect,
  )
  assert_eq(p.exit_code, 0, msg=p.stderr_text())
  let info = @json.parse(p.stdout_text())
  let sha = field(info, "sha256")
  let size = field(info, "size")
  let source = if network {
    ["--url", "https://example.invalid/" + name, "--cents", "9"]
  } else {
    []
  }
  dev_write(
    exe,
    env,
    ["source", name + "@" + version, "--sha256", sha, "--bytes", size, ..source],
  )
  |> ignore
  let path = home + "/.dockhand/cache/" + sha + ".tar.gz"
  if !network {
    @fs.mkdir(home + "/.dockhand/cache", recursive=true, allow_existing=true)
    @fs.write_binary(path, @fs.read_binary(home + "/" + name))
  }
  (path, size)
}

///|
async test "cached tools deduplicate and verify as standard users with explicit login handoff" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    let args = [
      "apply", "sample", "--template", "agent@1", "--template", "base@1",
    ]
    let dry = ["dev", ..args, "--dry-run"]
    assert_true(
      invoke(exe, env, dry) is { "plan": { "blocked": "source", .. }, .. },
    )
    archive(exe, env, home, "jq", "1.7.1") |> ignore
    archive(exe, env, home, "codex", "0.80.0") |> ignore
    let preview = invoke(exe, env, dry)
    assert_true(
      preview
      is {
        "uid": 600,
        "plan": {
          "tools": [_, _],
          "download_bytes": "0",
          "estimated_cents": 0,
          "blocked": "",
          ..
        },
        ..
      },
      msg=preview.stringify(),
    )
    assert_false(@fs.exists(home + "/.dockhand/current"))
    let result = dev_write(exe, env, args)
    assert_true(
      result
      is {
        "last": {
          "state": "active",
          "rows": [
            { "observed": "1.7.1", .. },
            { "login": "handoff", "observed": "0.80.0", .. },
          ],
          ..
        },
        ..
      },
      msg=result.stringify(),
    )
    assert_true(@fs.exists(home + "/.dockhand/current/bin/jq"))
    assert_true(invoke(exe, env, ["dev", ..args]) is { "changed": False, .. })
    @fs.write_text(home + "/authenticated", "")
    let live = invoke(exe, env, ["dev", "inspect", "sample"])
    assert_true(
      live
      is {
        "plan": {
          "tools": [_, { "status": { "login": "authenticated", .. }, .. }],
          ..
        },
        ..
      },
      msg=live.stringify(),
    )
    assert_false(
      invoke(exe, env, ["db", "export"])
      .stringify()
      .contains("private-diagnostic"),
    )
    let undo = args_of(field(result, "undo"))
    let plan = invoke(exe, env, undo)
    invoke(exe, env, args_of(field(plan, "confirm"))) |> ignore
    assert_false(@fs.exists(home + "/.dockhand/current"))
  })
}

///|
async test "a personal proxy never falls through to direct and failed downloads resume from verified tools" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    @fs.write_text(
      home + "/bin/curl",
      @fs.read_text("tests/fake/dev-curl"),
      permission=0o700,
    )
    @fs.write_text(home + "/proxy.env", "preserve")
    env["HTTPS_PROXY"] = "unrelated"
    env["https_proxy"] = "http://127.0.0.1:1"
    archive(exe, env, home, "jq", "1.7.1") |> ignore
    let (_, size) = archive(exe, env, home, "node", "22.14.0", network=true)
    let offline = ["apply", "sample", "--template", "web@1", "--proxy"]
    let args = [..offline, "--download", size]
    let dry = ["dev", ..args, "--dry-run"]
    let blocked = invoke(exe, env, dry)
    assert_true(
      blocked
      is {
        "proxy_port": 30098,
        "plan": { "proxy": "offline", "blocked": "proxy", .. },
        ..
      },
      msg=blocked.stringify(),
    )
    invoke(exe, env, ["dev", ..args], code=18) |> ignore
    assert_false(@fs.exists(home + "/transfers"))
    @fs.write_text(home + "/listener", "")
    @fs.write_text(home + "/foreign", "")
    assert_true(
      invoke(exe, env, dry) is { "plan": { "blocked": "proxy", .. }, .. },
    )
    @fs.remove(home + "/foreign")
    let cost = invoke(exe, env, ["dev", ..offline, "--dry-run"])
    assert_true(
      cost
      is {
        "plan": {
          "blocked": "budget",
          "estimated_cents": 9,
          "download_bytes": String(n),
          ..
        },
        ..
      } &&
      n == size,
      msg=cost.stringify(),
    )
    @fs.write_text(home + "/fail", "")
    let failure = dev_write(exe, env, args, code=18)
    assert_true(failure.stringify().contains("dockhand dev inspect sample"))
    let view = invoke(exe, env, ["dev", "inspect", "sample"])
    assert_true(
      view
      is {
        "last": {
          "rows": [{ "step": "ready", .. }, { "step": "proxy_download", .. }],
          ..
        },
        "active": { "templates": ["none"], .. },
        ..
      },
      msg=view.stringify(),
    )
    assert_false(@fs.exists(home + "/.dockhand/current"))
    @fs.remove(home + "/fail")
    @fs.remove(home + "/.dockhand/cache", recursive=true)
    let ok = dev_write(exe, env, args)
    assert_true(
      ok is { "active": { "templates": ["web@1"], "proxy": True, .. }, .. },
    )
    assert_eq(@fs.read_text(home + "/transfers"), "--proxy\n--proxy\n")
    assert_eq(@fs.read_text(home + "/proxy.env"), "preserve")
    assert_false(@fs.read_text(home + "/.zshenv").contains("proxy"))
    @fs.remove(home + "/listener")
    let inspect = invoke(exe, env, ["dev", "inspect", "sample"])
    assert_true(
      inspect is { "plan": { "proxy": "offline", "state": "active", .. }, .. },
    )
    assert_true(
      invoke(exe, env, ["dev", ..offline]) is { "changed": False, .. },
    )
  })
}

///|
async test "a wrong version preserves active tools and rollback reselects the last working set" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    let (file, _) = archive(exe, env, home, "jq", "1.7.1")
    let base = ["apply", "sample", "--template", "base@1"]
    @fs.write_text(file, "broken")
    assert_true(
      invoke(exe, env, ["dev", ..base, "--dry-run"])
      is { "plan": { "blocked": "checksum", .. }, .. },
    )
    @fs.write_binary(file, @fs.read_binary(home + "/jq"))
    dev_write(exe, env, base) |> ignore
    let bin = home + "/.dockhand/current/bin/jq"
    let previous = @fs.read_text(bin)
    dev_write(exe, env, ["define", "base@2", "--pin", "jq@1.8"]) |> ignore
    archive(exe, env, home, "jq", "1.8", observed="1.80") |> ignore
    dev_write(exe, env, ["apply", "sample", "--template", "base@2"], code=18)
    |> ignore
    let view = invoke(exe, env, ["dev", "inspect", "sample"])
    assert_true(
      view
      is {
        "last": { "rows": [{ "step": "version", "observed": "1.80", .. }], .. },
        "active": { "templates": ["base@1"], .. },
        ..
      },
      msg=view.stringify(),
    )
    assert_eq(@fs.read_text(bin), previous)
    dev_write(exe, env, ["define", "base@3", "--pin", "jq@1.8.1"]) |> ignore
    archive(exe, env, home, "jq", "1.8.1") |> ignore
    @fs.write_text(home + "/location-error", "")
    let broken = dev_write(
      exe,
      env,
      ["apply", "sample", "--template", "base@3"],
      code=18,
    )
    assert_true(
      broken.stringify().contains("jq@1.8.1 version"),
      msg=broken.stringify(),
    )
    assert_eq(@fs.read_text(bin), previous)
    @fs.remove(home + "/location-error")
    let upgraded = dev_write(exe, env, [
      "apply", "sample", "--template", "base@3",
    ])
    assert_true(@fs.read_text(bin).contains("1.8.1"))
    let rollback = invoke(exe, env, args_of(field(upgraded, "undo")))
    invoke(exe, env, args_of(field(rollback, "confirm"))) |> ignore
    assert_eq(@fs.read_text(bin), previous)
    apply_user(exe, env, ["add", "second"]) |> ignore
    assert_true(
      invoke(exe, env, [
        "dev", "apply", "second", "--template", "base@1", "--dry-run",
      ])
      is { "plan": { "blocked": "cache", .. }, .. },
    )
    @fs.write_text(root + "/admin", "")
    invoke(exe, env, ["dev", ..base], code=18) |> ignore
    @fs.remove(root + "/admin")
    apply_user(exe, env, ["suspend", "sample"]) |> ignore
    invoke(exe, env, ["dev", ..base], code=18) |> ignore
  })
}

///|
async test "served development plans bind the owner and stale cache observations" {
  with_store(db => {
    served(
      ["--db", db],
      s => {
        let via = ["--server", s.url, ..s.access]
        answered(reviewed_command([..via, "user", "add", "sample"])) |> ignore
        let home = s.err.strip_suffix("/err.log").unwrap().to_owned() +
          "/Users/sample"
        let root = @tempdir.make("dockhand-dev-")
        defer @fs.remove(root, recursive=true)
        let (_, env) = fixture(root, [])
        env["DOCKHAND_DB"] = db
        archive(binary(), env, home, "jq", "1.7.1") |> ignore
        let args = ["dev", "apply", "sample", "--template", "base@1"]
        let line = reviewed_command([..via, ..args])
        let other = credential(db, "other", "owner")
        assert_eq(
          ran(
            [
              "--server",
              s.url,
              "@credential",
              other,
              ..args,
              "--confirm",
              line.last().unwrap(),
            ],
          ).0,
          29,
        )
        let fresh = reviewed_command([..via, ..args])
        assert_true(answered(line) is { "last": { "state": "active", .. }, .. })
        assert_eq(ran(fresh).0, 32)
        assert_true(
          answered([..via, "dev", "inspect", "sample"])
          is { "plan": { "state": "active", .. }, .. },
        )
      },
      setup=account_tools,
    )
  })
}

///|
async test "interrupted development writes resume once under competing confirmations" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    @fs.write_text(
      home + "/bin/curl",
      @fs.read_text("tests/fake/dev-curl"),
      permission=0o700,
    )
    let (_, size) = archive(exe, env, home, "jq", "1.7.1", network=true)
    let args = [
      "dev", "apply", "sample", "--template", "base@1", "--download", size,
    ]
    let confirm = args_of(field(invoke(exe, env, args), "confirm"))
    @fs.write_text(home + "/interrupt", "")
    @async.with_task_group(group => {
      let child = @process.spawn(
        group,
        exe,
        confirm,
        inherit_env=false,
        extra_env=env,
        stdin=Empty,
        stdout=Discard,
        stderr=Discard,
        accepted_exit_code=_ => true,
      )
      @async.with_timeout(10000, () => {
        while !@fs.exists(home + "/interrupted") {
          @async.sleep(20)
        }
      })
      terminate(child.pid)
      ended(child, "dev apply") |> ignore
    })
    let pending = invoke(exe, env, ["dev", "inspect", "sample"])
    assert_true(
      pending
      is { "desired": { "templates": ["base@1"], .. }, "last": Null, .. },
      msg=pending.stringify(),
    )
    @fs.remove(home + "/interrupt")
    let retry = args_of(field(invoke(exe, env, args), "confirm"))
    let codes = []
    @async.with_task_group(group => {
      for _ in 0..<2 {
        group.spawn_bg(() => {
          let p = @process.run(
            exe,
            retry,
            inherit_env=false,
            extra_env=env,
            stdin=Empty,
            stdout=Collect,
            stderr=Collect,
            accepted_exit_code=_ => true,
          )
          codes.push(p.exit_code)
        })
      }
    })
    codes.sort()
    assert_eq(codes, [0, 30])
    assert_eq(@fs.read_text(home + "/transfers"), "-o\n-o\n")
    assert_true(invoke(exe, env, args) is { "changed": False, .. })
  })
}

///|
async test "development templates migrate a store with existing relay site and account intent" {
  with_store(db => {
    let previous = @db.open(db, migrations=@core.migrations[:11].to_owned())
    previous.write(dry_run=false, tx => {
      tx.execute("UPDATE relay SET site='existing',revision=4", [])
      tx.execute(
        "INSERT INTO accounts(name,base,guid,pending,revision) VALUES('sample',30000,'fixture','add',1)",
        [],
      )
    })
    |> ignore
    previous.close()
    let catalog = answered(["--db", db, "dev", "catalog"])
    assert_true(catalog is { "templates": { "base@1": ["jq@1.7.1"], .. }, .. })
    assert_true(
      answered(["--db", db, "db", "export"])
      is {
        "version": 14,
        "tables": {
          "relay": [{ "site": "existing", "revision": 4, .. }],
          "accounts": [{ "name": "sample", "pending": "add", .. }],
          "development": [],
          "packages": [],
          ..
        },
        ..
      },
    )
  })
}

///|
async test "a reviewed mihomo pin binds its standalone binary and the proxy CLI refuses a different home" {
  user_fixture((exe, root, env) => {
    apply_user(exe, env, ["add", "sample"]) |> ignore
    let home = root + "/Users/sample"
    let (cache, _) = archive(exe, env, home, "mihomo", "1.2.3")
    dev_write(exe, env, ["define", "base@2", "--pin", "mihomo@1.2.3"]) |> ignore
    let apply = ["apply", "sample", "--template", "base@2"]
    dev_write(exe, env, apply) |> ignore
    let receipt = home + "/.dockhand/tools/mihomo@1.2.3/.verified"
    assert_eq(@fs.read_text(receipt).length(), 64)
    @fs.remove(cache)
    @fs.write_text(receipt, "bad")
    assert_true(
      invoke(exe, env, ["dev", ..apply, "--dry-run"])
      is { "plan": { "blocked": "cache", .. }, .. },
    )
    assert_false(test_manual.paths.any(path => path.has_prefix("/proxy")))
    env["DOCKHAND_SERVER"] = "https://invalid.invalid"
    let refused = invoke(
      exe,
      env,
      ["proxy", "run", "--", "git", "clone", "--help"],
      code=1,
    )
    assert_true(refused is { "error": "proxy_unavailable", .. })
    assert_false(@fs.exists(root + "/.dockhand/proxy"))
  })
}
