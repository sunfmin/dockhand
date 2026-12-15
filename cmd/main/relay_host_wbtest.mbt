///|
let init_host : ReadOnlyArray[String] = [
  "relay-host", "init", "--provider", "vmiss", "--public", "11.0.0.1", "--peer",
  "personal",
]

///|
async test "relay host intent resumes across local and authenticated commands" {
  with_served(s => {
    let remote = ["--server", s.url, ..s.access]
    let preview = answered([..remote, ..init_host, "--dry-run"])
    assert_true(
      preview is { "changed": True, "undo": ["dockhand relay-host retire"], .. },
    )
    let plan = answered([..s.here, ..init_host])
    let apply = answered(
      [..s.here, ..init_host, "--confirm", field(plan, "plan_id")],
    )
    assert_eq(preview, apply)
    assert_true(answered([..remote, ..init_host]) is { "changed": False, .. })
    let capacity = answered([..remote, "relay-host", "capacity"])
    assert_true(
      capacity
      is {
        "traffic": "unknown",
        "bandwidth_mbps": "unknown",
        "expires": "unknown",
        ..
      },
    )
    let retire = [..remote, "relay-host", "retire"]
    let confirm = field(answered(retire), "plan_id")
    assert_true(
      answered([..retire, "--confirm", confirm])
      is { "changed": True, "undo": [String(_)], .. },
    )
    assert_true(
      answered([..s.here, "relay-host", "retire"]) is { "changed": False, .. },
    )
  })
}

///|
let personal =
  #|{"BackendState":"Running","Self":{"ID":"here","UserID":17,"Online":true},"Peer":{"key":{"ID":"personal","UserID":17}}}

///|
async fn host_tools(root : String) -> Unit {
  let fake = @fs.read_text("tests/fake/relay-host")
  for
    tool in [
      "cat", "systemctl", "ip", "ss", "sysctl", "nft", "conntrack", "tailscale",
    ] {
    @fs.write_text(root + "/" + tool, fake, permission=0o700)
  }
  @fs.write_text(root + "/distro", "ID=ubuntu\n")
  @fs.write_text(root + "/identity", personal)
}

///|
async fn init_site(
  exe : String,
  env : Map[String, String],
  args : Array[String],
) -> Unit {
  let id = field(invoke(exe, env, args), "plan_id")
  invoke(exe, env, [..args, "--confirm", id]) |> ignore
}

///|
async test "Ubuntu and AlmaLinux resume personal login without implying UDP" {
  service_fixture("Linux", (exe, root, env) => {
    host_tools(root)
    init_site(exe, env, [..init_host])
    async fn check() {
      invoke(exe, env, ["relay-host", "check"])
    }
    @fs.write_text(
      root + "/identity",
      "{\"BackendState\":\"NeedsLogin\",\"AuthURL\":\"private\"}",
    )
    let login = check()
    assert_eq(field(login, "resume"), "dockhand relay-host check")
    assert_true(
      login
      is {
        "os": "ubuntu",
        "identity": "login_required",
        "install": String(cmd),
        ..
      } &&
      cmd.contains("apt-get"),
      msg=login.stringify(),
    )
    assert_false(login.stringify().contains("private"))
    @fs.write_text(root + "/distro", "ID=\"almalinux\"\n")
    @fs.write_text(root + "/identity", personal)
    let ready = check()
    assert_eq(invoke(exe, env, args_of(field(login, "resume"))), ready)
    assert_true(
      ready
      is {
        "os": "almalinux",
        "identity": "verified",
        "udp": [],
        "missing": [],
        "install": String(cmd),
        ..
      } &&
      cmd.contains("dnf"),
      msg=ready.stringify(),
    )
    @fs.write_text(
      root + "/identity",
      personal.replace(
        old="\"Online\":true",
        new="\"Online\":true,\"Tags\":[\"tag:x\"]",
      ),
    )
    assert_eq(field(check(), "identity"), "unverified")
    @fs.write_text(root + "/identity", personal.replace(old="17", new="18"))
    assert_eq(field(check(), "identity"), "unverified")
    @fs.write_text(
      root + "/identity",
      "{\"BackendState\":\"NeedsMachineAuth\"}",
    )
    assert_eq(field(check(), "identity"), "approval_required")
    @fs.write_text(root + "/identity", personal)
    @fs.write_text(root + "/prefs", "{\"RunSSH\":true}")
    assert_eq(field(check(), "identity"), "review_preferences")
    @fs.remove(root + "/conntrack")
    assert_true(check() is { "missing": ["conntrack"], .. })
    assert_false(@fs.exists(root + "/unexpected"))
  })
}

///|
async fn cloud_fixture(
  body : async (String, String, Map[String, String]) -> Unit,
) -> Unit {
  service_fixture("Linux", (exe, root, env) => {
    host_tools(root)
    @fs.write_text(root + "/optokens", "#!/bin/sh\nexit 1\n", permission=0o700)
    env["DOCKHAND_DB"] = root + "/store"
    env["TENCENTCLOUD_SECRET_ID"] = "ambient"
    env["TENCENTCLOUD_TOKEN"] = "ambient"
    init_site(exe, env, [
      "relay-host", "init", "--provider", "lighthouse", "--public", "11.0.0.1", "--peer",
      "personal", "--region", "ap-test", "--instance", "lhins-test",
    ])
    body(exe, root, env)
  })
}

///|
async test "Lighthouse capacity isolates optokens and preserves unknown readings" {
  cloud_fixture((exe, root, env) => {
    async fn read() {
      invoke(exe, env, ["relay-host", "capacity"])
    }
    assert_true(read() is { "expires": "unknown", "traffic": "unknown", .. })
    cloud_tools(root)
    let got = read()
    assert_true(
      got
      is {
        "expires": "2030-01-01T00:00:00Z",
        "bandwidth_mbps": 30,
        "traffic": [{ "used_bytes": 7, "remaining_bytes": 0, .. }],
        ..
      },
      msg=got.stringify(),
    )
    assert_false(got.stringify().contains("private"))
    @fs.write_text(root + "/offline", "")
    assert_true(read() is { "traffic": "unknown", "bandwidth_mbps": 30, .. })
  })
}

///|
fn test_route(ip : String) -> @core.Route {
  {
    id: "41000",
    public_ip: ip,
    bind: "10.0.0.1",
    to: "11.0.0.2:5000",
    node: "",
    system: "",
    reporter: "",
    access: "",
    pin: "",
  }
}

///|
async fn candidate(root : String, ip~ : String = "11.0.0.1") -> Unit {
  let route = test_route(ip)
  let store = @db.open(root + "/store", migrations=@core.migrations)
  defer store.close()
  store.write(dry_run=false, tx => {
    tx.execute("UPDATE relay SET entries=?", [
      Text(ToJson::to_json([route]).stringify()),
    ])
  })
  |> ignore
  @fs.write_text(
    root + "/rules",
    route
    .rules()
    .replace_all(old="\n}\nchain", new="\n  }\nchain")
    .replace(old="\n}\n}", new="\n  }\n}"),
  )
}

///|
async test "firewall adds only a reviewed live UDP port and reconciles a lost answer" {
  cloud_fixture((exe, root, env) => {
    let args = ["relay-host", "firewall", "41000", "--source", "11.0.0.3/32"]
    invoke(exe, env, args, code=18) |> ignore
    candidate(root)
    assert_true(
      invoke(exe, env, [..args, "--dry-run"])
      is { "changed": True, "status": "unchecked", "undo": Null, .. },
    )
    assert_true(
      invoke(exe, env, args) is { "status": "unknown", "changed": False, .. },
    )
    cloud_tools(root)
    @fs.write_text(root + "/busy", "")
    invoke(exe, env, args, code=18) |> ignore
    assert_false(@fs.exists(root + "/calls"))
    @fs.remove(root + "/busy")
    let plan = field(invoke(exe, env, args), "plan_id")
    @fs.write_text(root + "/drift", "")
    invoke(exe, env, [..args, "--confirm", plan], code=32) |> ignore
    assert_false(@fs.exists(root + "/added"))
    @fs.remove(root + "/drift")
    @fs.write_text(root + "/failed", "")
    let fail_id = field(invoke(exe, env, args), "plan_id")
    let failure = invoke(exe, env, [..args, "--confirm", fail_id], code=18)
    assert_true(field(failure, "error").contains("unverified"))
    @fs.remove(root + "/failed")
    let id = field(invoke(exe, env, args), "plan_id")
    let ok = invoke(exe, env, [..args, "--confirm", id])
    assert_true(
      ok is { "changed": True, "status": "verified", "undo": Null, .. },
      msg=ok.stringify(),
    )
    assert_true(
      invoke(exe, env, args) is { "changed": False, "status": "present", .. },
    )
    @fs.write_text(root + "/deny", "")
    let err = invoke(exe, env, args, code=18)
    assert_true(field(err, "error").contains("conflict"))
    assert_eq(
      @fs.read_text(root + "/calls").split("CreateFirewallRules").count(),
      3,
    )
    assert_false(@fs.read_text(root + "/calls").contains("private"))
    assert_false(@fs.exists(root + "/unexpected"))
  })
}

///|
async test "a failed candidate trial preserves the old relay and requires both payload directions" {
  cloud_fixture((exe, old, prior) => {
    candidate(old, ip="11.0.0.9")
    let inspect = ["relay", "inspect", "41000"]
    let before = invoke(exe, prior, inspect)
    assert_true(before is { "entries": [{ "observed": "matched", .. }], .. })
    cloud_fixture((_, root, env) => {
      candidate(root)
      let args = [
        "relay-host",
        "replace",
        "41000",
        "--evidence",
        root + "/trial",
      ]
      let now = @env.now().to_double()
      let trial =
        $|{"kind":"dockhand.relay-trial","version":1,"listener":"11.0.0.1:41000","target":"11.0.0.2:5000",
        $|"observations":{"kind":"dockhand.observations","version":1,"hosts":[],"start_ms":\{now-1000},"end_ms":\{now},"samples":[
        $|{"source":"relay","node":"system","side":"a","a_port":4000,"b_port":5000,"id":1,"start_ms":\{now-1000},"end_ms":\{now},"measure":"payload","path":"udp","value":7},
        $|{"source":"relay","node":"system","side":"b","a_port":4000,"b_port":5000,"id":1,"start_ms":\{now-1000},"end_ms":\{now},"measure":"payload","path":"udp","value":8}]}}
      for
        bad in [
          trial.replace(old=":8}", new=":0}"),
          trial.replace(old=":41000", new=":41001"),
          trial.replace(old="udp", new="direct"),
          trial.replace_all(old="\{now-1000}", new="1"),
          trial.replace(old="5000,", new="5001,"),
        ] {
        @fs.write_text(root + "/trial", bad)
        let error = invoke(exe, env, args, code=18)
        assert_true(field(error, "error").contains("old"))
        assert_eq(invoke(exe, prior, inspect), before)
      }
      @fs.write_text(root + "/trial", trial)
      assert_true(
        invoke(exe, env, args) is { "verified": True, "port": "41000", .. },
      )
      assert_false(@fs.exists(root + "/calls"))
      assert_false(@fs.exists(root + "/unexpected"))
      assert_eq(invoke(exe, prior, inspect), before)
    })
  })
}

///|
async test "migration and retirement preserve system Rex and DERP listener intent" {
  with_store(db => {
    let system = test_route("11.0.0.1")
    let entries = ToJson::to_json([
      system,
      { ..system, id: "derp", to: "", access: "verified", pin: "a".repeat(64), },
      {
        ..system,
        id: "41001",
        system: "41000",
        node: "rex",
        to: "11.0.0.2:5001",
      },
    ]).stringify()
    let old = @db.open(db, migrations=@core.migrations[:10].to_owned())
    old.write(dry_run=false, tx => {
      tx.execute(
        "INSERT INTO accounts(name,base,guid,pending,revision) VALUES('sample',4100,'fixture','restore',2)",
        [],
      )
      tx.execute(
        "INSERT INTO udp_leases(uid,node,port,tag,revision) VALUES(600,'rex',4100,'fixture',7)",
        [],
      )
      tx.execute("UPDATE relay SET entries=?,revision=3", [Text(entries)])
    })
    |> ignore
    old.close()
    let init = ["--db", db, ..init_host]
    let plan = answered(init)
    assert_true(
      @json.parse(field(plan, "plan"))
      is {
        "drain_order": ["41001", "41000"],
        "preserved": ["41000", "derp", "41001"],
        ..
      },
    )
    answered([..init, "--confirm", field(plan, "plan_id")]) |> ignore
    let preview = answered([
      "--db", db, "relay-host", "firewall", "41000", "--source", "11.0.0.3/32", "--dry-run",
    ])
    assert_true(
      preview
      is { "status": "unknown", "changed": False, "manual": String(help), .. } &&
      help.contains("app.vmiss.com"),
    )
    let retire = ["--db", db, "relay-host", "retire"]
    let result = answered(
      [..retire, "--confirm", field(answered(retire), "plan_id")],
    )
    assert_true(result is { "after": Null, "changed": True, .. })
    let current = @db.open(db, migrations=@core.migrations)
    defer current.close()
    current.read(tx => {
      assert_eq(
        tx.query("SELECT pending FROM accounts WHERE name='sample'", [])[0].text(
          0,
        ),
        "restore",
      )
      assert_eq(
        tx.query("SELECT port FROM udp_leases WHERE node='rex'", [])[0].int(0),
        4100,
      )
      let row = tx.query("SELECT entries,revision,site FROM relay", [])[0]
      assert_eq((row.text(0), row.int(1), row.text(2)), (entries, 5, ""))
    })
  })
}

///|
async fn cloud_tools(root : String) -> Unit {
  let fake = @fs.read_text("tests/fake/lighthouse")
  for tool in ["optokens", "tccli"] {
    @fs.write_text(root + "/" + tool, fake, permission=0o700)
  }
}

///|
async test "interrupted firewall confirmation leaves concurrent reviewers one rule" {
  let mut interrupted_home = ""
  cloud_fixture((exe, root, env) => {
    cloud_tools(root)
    candidate(root)
    let args = ["relay-host", "firewall", "41000", "--source", "11.0.0.3/32"]
    async fn plan() {
      [..args, "--confirm", field(invoke(exe, env, args), "plan_id")]
    }
    let first = plan()
    let second = plan()
    @fs.write_text(root + "/pause", "")
    @async.with_task_group(group => {
      let runner = @process.spawn(
        group,
        exe,
        first,
        inherit_env=false,
        extra_env=env,
        stdout=Discard,
        stderr=Discard,
        accepted_exit_code=_ => true,
      )
      @async.with_timeout(5000, () => {
        while !@fs.exists(root + "/added") {
          @async.sleep(10)
        }
      })
      // SIGKILL skips the child's defer. The fixture must own its private HOME.
      interrupted_home = @fs.read_text(root + "/cloud-home").trim().to_owned()
      assert_true(interrupted_home.has_prefix(root + "/dockhand-cloud-"))
      assert_true(@fs.exists(interrupted_home))
      group.spawn_bg(() => invoke(exe, env, second, code=32) |> ignore)
      @process.run("kill", ["-KILL", runner.pid.to_string()]) |> ignore
      ended(runner, "the killed runner") |> ignore
      @fs.remove(root + "/pause")
    })
    assert_true(
      invoke(exe, env, args) is { "status": "present", "changed": False, .. },
    )
    assert_eq(
      @fs.read_text(root + "/calls").split("CreateFirewallRules").count(),
      2,
    )
  })
  assert_false(@fs.exists(interrupted_home))
}
