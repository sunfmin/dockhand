///|
async fn mac_fixture(root : String) -> Map[String, String] {
  let (_, env) = fixture(root, [])
  let fake = @fs.read_text("tests/fake/mac")
  for
    tool in [
      "uname", "id", "scutil", "defaults", "pmset", "launchctl", "plutil", "tailscale",
      "socketfilterfw", "profiles", "codesign", "csreq", "sqlite3", "tccutil", "ssh",
      "stat",
    ] {
    let path = root + "/" + tool
    @fs.write_text(path, fake)
    @fs.chmod(path, 0o700)
  }
  env
}

///|
fn status_of(result : Json, step : String) -> String raise {
  guard result is { "steps": Array(rows), .. } else { fail(result.stringify()) }
  for row in rows {
    if row is { "step": String(key), "status": String(status), .. } &&
      key == step {
      if status == "pending" {
        assert_true(field(row, "fix") != "")
      }
      return status
    }
  }
  fail("no \{step} in \{result.stringify()}")
}

///|
async test "Hexnode bootstrap resumes without taking over remote access" {
  let root = @tempdir.make("dockhand-mac-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  let script = field(invoke(exe, env, ["mac", "bootstrap", "desk"]), "script")
  let file = root + "/setup.sh"
  @fs.write_text(file, script)
  async fn setup(mode) {
    invoke("/bin/bash", env, [file, mode])
  }
  let preview = setup("--dry-run")
  assert_true(
    preview is { "changed": True, "undo": Null, "irreversible": String(_), .. },
  )
  @fs.write_text(root + "/user", "")
  let denied = setup("--apply")
  assert_eq(status_of(denied, "admin"), "pending")
  assert_true(denied is { "changed": False, .. })
  assert_false(@fs.exists(root + "/writes"))
  assert_eq(
    status_of(invoke(exe, env, ["mac", "check", "desk"]), "admin"),
    "pending",
  )
  @fs.remove(root + "/user")
  @fs.write_text(root + "/interrupt", "")
  @async.with_task_group(group => {
    let child = @process.spawn(
      group,
      "/bin/bash",
      [file, "--apply"],
      inherit_env=false,
      extra_env=env,
      stdin=Empty,
      stdout=Discard,
      stderr=Discard,
      accepted_exit_code=_ => true,
    )
    for i = 0; !@fs.exists(root + "/ComputerName"); i = i + 1 {
      if i == 200 {
        fail("setup never reached first write")
      }
      @async.sleep(10)
    }
    terminate(child.pid)
    ended(child, "the setup script") |> ignore
  })
  @fs.remove(root + "/interrupt")
  assert_false(@fs.exists(root + "/HostName"))
  @fs.write_text(root + "/fail", "")
  let partial = setup("--apply")
  for key in ["power", "boot", "login", "allow", "ssh", "firewall"] {
    assert_eq(status_of(partial, key), "pending")
  }
  for key in ["name", "screen", "updates"] {
    assert_eq(status_of(partial, key), "ready")
  }
  @fs.remove(root + "/fail")
  @fs.write_text(root + "/staged", "")
  @fs.write_text(root + "/desktop", "")
  assert_eq(status_of(setup("--apply"), "boot"), "pending")
  assert_false(@fs.exists(root + "/boot"))
  @fs.remove(root + "/desktop")
  let next = setup("--apply")
  for key in ["power", "boot", "allow"] {
    assert_eq(status_of(next, key), "ready", msg=next.stringify())
  }
  let writes = @fs.read_text(root + "/writes")
  assert_eq(writes.split("scutil --set ComputerName").collect().length(), 2)
  assert_true(
    writes.contains("pmset -a sleep 0") &&
    writes.contains("autorestart 1 womp 1"),
  )
  assert_true(setup("--apply") is { "changed": False, .. })
  assert_eq(@fs.read_text(root + "/writes"), writes)
  assert_false(@fs.exists(root + "/unexpected"))
  assert_false(@fs.exists(root + "/.local"))
}

///|
async test "Mac acceptance requires live screen grants and the current daemon requirement" {
  let root = @tempdir.make("dockhand-mac-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  async fn check() {
    invoke(exe, env, ["mac", "check", "desk"])
  }
  async fn profile() {
    field(invoke(exe, env, ["mac", "profile"]), "mobileconfig")
  }
  let fresh = check()
  assert_eq(field(fresh, "resume"), "dockhand mac check desk")
  assert_true(fresh is { "ready": False, "host": Null, .. })
  for
    key in ["login", "ssh", "mdm", "agent", "recording", "control", "full_disk"] {
    assert_eq(status_of(fresh, key), "pending")
  }
  let refused = invoke(exe, env, ["mac", "profile"], code=18)
  assert_true(refused is { "faults": [{ "fix": String(_), .. }], .. })
  let args = ["mac", "apply", "desk"]
  assert_true(
    invoke(exe, env, [..args, "--dry-run"]) is { "changed": True, .. },
  )
  assert_false(@fs.exists(root + "/.local"))
  assert_false(@fs.exists(root + "/writes"))
  let id = field(invoke(exe, env, args), "plan_id")
  @fs.write_text(root + "/screen", "")
  invoke(exe, env, [..args, "--confirm", id], code=32) |> ignore
  assert_false(@fs.exists(root + "/writes"))
  for
    flag in [
      "staged", "boot", "login", "ssh_enabled", "agent", "firewall", "mdm", "recording",
    ] {
    @fs.write_text(root + "/" + flag, "")
  }
  @fs.write_text(root + "/signature", "identifier \"test\" and anchor apple")
  @fs.write_text(root + "/grant", "fade0c0001")
  let plan = invoke(exe, env, args)
  let result = invoke(exe, env, [..args, "--confirm", field(plan, "plan_id")])
  assert_true(
    result is { "changed": True, "undo": Null, .. },
    msg=result.stringify(),
  )
  assert_true(invoke(exe, env, args) is { "changed": False, .. })
  let writes = @fs.read_text(root + "/writes")
  let missing = check()
  assert_eq(invoke(exe, env, args_of(field(fresh, "resume"))), missing)
  assert_eq(status_of(missing, "control"), "pending")
  @fs.write_text(root + "/control", "")
  let good = check()
  assert_true(
    good is { "ready": True, "host": "net-a/self", .. },
    msg=good.stringify(),
  )
  assert_false(good.stringify().contains("do-not-emit"))
  let before = profile()
  assert_true(
    before.contains("<string>/usr/local/bin/tailscaled</string>") &&
    before.contains("SystemPolicyAllFiles"),
  )
  assert_eq(profile(), before)
  @fs.write_text(root + "/signature", "identifier \"x&y<z>\"")
  assert_eq(status_of(check(), "full_disk"), "pending")
  assert_true(profile().contains("x&amp;y&lt;z&gt;"))
  @fs.write_text(root + "/grant", "fade0c0002")
  assert_eq(status_of(check(), "full_disk"), "ready")
  @fs.write_text(root + "/denied", "")
  let unreadable = check()
  for key in ["recording", "control", "full_disk"] {
    assert_eq(status_of(unreadable, key), "pending")
  }
  @fs.write_text(root + "/invalid", "")
  invoke(exe, env, ["mac", "profile"], code=18) |> ignore
  assert_eq(@fs.read_text(root + "/writes"), writes)
  assert_false(@fs.exists(root + "/unexpected"))
}

///|
async test "Mac setup rejects hostile labels and misplaced review options" {
  for
    bad in [
      ["bootstrap", "a;id"],
      ["profile", "desk"],
      ["apply"],
      ["check", "desk", "--dry-run"],
    ] {
    let (code, text, _) = run(["mac", ..bad])
    assert_eq(code, 2)
    assert_true(
      @json.parse(text)
      is { "faults": [{ "code": "usage", "fix": String(fix), .. }], .. } &&
      fix.contains("dockhand mac --help"),
    )
  }
}

///|
/// Share the wait between two isolated checks. Mac setup has one slow
/// program. Account activation has two directory reads, each within READ_MS.
async test "a slow program leaves the Mac check complete" {
  let root = @tempdir.make("dockhand-mac-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let slow = (@service.READ_MS + 500).to_double() / 1000.0
  @fs.write_text(
    root + "/pmset",
    "#!/bin/sh\n/bin/sleep \{slow}\ncat \"$HOME/power\"\n",
  )
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      let fresh = invoke(binary(), env, ["mac", "check", "desk"])
      assert_eq(status_of(fresh, "power"), "pending")
      assert_eq(status_of(fresh, "login"), "pending")
    })
    user_fixture((exe, account, tools) => {
      let dscl = account + "/dscl"
      @fs.write_text(
        dscl,
        "#!/bin/bash\n/bin/sleep \{slow / 2.0}\n" + @fs.read_text(dscl),
      )
      let plan = invoke(exe, tools, ["user", "add", "sample", "--dry-run"])
      assert_true(plan is { "uid": 600, "busy": False, "port_base": 30000, .. })
    })
  })
}
