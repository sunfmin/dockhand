///|
async test "incidents starts at a resumable snapshot" {
  with_store(db => {
    assert_eq(answered(["--db", db, "incidents"]), {
      "incidents": [],
      "cursor": "0",
    })
  })
}

///|
async fn managers(root : String, os : String) -> Unit {
  @fs.write_text(root + "/os", os)
  let fake = @fs.read_text("tests/fake/manager")
  for name in ["uname", "launchctl", "systemctl"] {
    @fs.write_text(root + "/" + name, fake, permission=0o700)
  }
}

///|
async fn service_fixture(
  os : String,
  body : async (String, String, Map[String, String]) -> Unit,
) -> Unit {
  let root = @tempdir.make("dockhand-service-")
  defer @fs.remove(root, recursive=true)
  let (_, env) = fixture(root, [])
  managers(root, os)
  body(binary(), root, env)
}

///|
async fn invoke(
  exe : String,
  env : Map[String, String],
  args : Array[String],
  code~ : Int32 = 0,
) -> Json {
  let p = @process.run(
    exe,
    args,
    extra_env=env,
    inherit_env=false,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq((p.exit_code, p.stderr_text()), (code, ""), msg=p.stdout_text())
  @json.parse(p.stdout_text())
}

///|
async test "both user managers require approval and verify lifecycle changes" {
  for os in ["Linux", "Darwin"] {
    service_fixture(os, (exe, root, env) => {
      async fn cli(args : Array[String]) {
        invoke(exe, env, ["service", ..args])
      }
      let dry = cli(["install", "--dry-run"])
      assert_true(dry is { "changed": True, .. })
      assert_false(@fs.exists(root + "/writes"))
      for verb in ["install", "stop", "start", "uninstall"] {
        let plan = cli([verb])
        let result = cli([verb, "--confirm", field(plan, "plan_id")])
        assert_true(result is { "changed": True, .. })
        assert_true(cli([verb]) is { "changed": False, .. })
        assert_eq(@fs.exists(root + "/active"), verb is ("install" | "start"))
      }
    })
  }
}

///|
async fn apply_service(
  exe : String,
  env : Map[String, String],
  args : Array[String],
  code~ : Int32 = 0,
) -> Json {
  let argv = ["service", ..args]
  let plan = invoke(exe, env, argv)
  let id = field(plan, "plan_id")
  assert_true(id != "", msg=plan.stringify())
  invoke(exe, env, [..argv, "--confirm", id], code~)
}

///|
/// Each boot starts fresh processes. Only the gates on job completion
/// use wall time. All due times and lease comparisons use SQLite's clock.
async fn boot(
  exe : String,
  env : Map[String, String],
  store : @db.Store,
  now : Int64,
  count : Int32,
) -> Unit {
  store.write(dry_run=false, tx => {
    tx.execute("INSERT OR REPLACE INTO store_config VALUES('job_clock_ms',?)", [
      Int64(now),
    ])
  })
  |> ignore
  @async.with_task_group(group => {
    let workers = []
    for _ in 0..<2 {
      let process = @process.spawn(
        group,
        exe,
        ["service", "run"],
        inherit_env=false,
        extra_env=env,
        stdin=Empty,
        stdout=Discard,
        stderr=Discard,
        accepted_exit_code=_ => true,
      )
      workers.push(process)
    }
    for i = 0; ; i = i + 1 {
      let jobs = @jobs.list(store)
      if jobs.length() == count && jobs.all(j => j.status == "done") {
        break
      }
      if i == 200 {
        fail("jobs at \{now}: \{ToJson::to_json(jobs).stringify()}")
      }
      @async.sleep(20)
    }
    for process in workers {
      terminate(process.pid)
      ended(process, "service run") |> ignore
    }
  })
}

///|
async test "concurrent boots isolate a third failure and reverify only an approved recovery" {
  service_fixture("Linux", (exe, root, env) => {
    async fn cli(args) {
      invoke(exe, env, args)
    }
    let install = apply_service(exe, env, ["install"])
    let pin = root +
      "/.local/share/dockhand/bin/dockhand-" +
      field(install, "build")
    let db = root + "/.local/share/dockhand/dockhand.db"
    let store = jobs_store(db)
    defer store.close()
    let tool = root + "/tailscale"
    let good = @fs.read_text(tool)
    @fs.write_text(tool, "#!/bin/sh\necho private-error >&2\nexit 1\n")
    boot(pin, env, store, 1000L, 3)
    assert_true(
      cli(["service", "status"])
      is {
        "checks": [
          { "result": "running", .. },
          { "failures": 1, "due": 121000, .. },
          { "object": "network", "due": 61000, .. },
        ],
        ..
      },
    )
    boot(pin, env, store, 61000L, 5)
    boot(pin, env, store, 121000L, 8)
    assert_true(
      cli(["service", "status"])
      is { "checks": [_, { "failures": 2, "due": 361000, .. }, _], .. },
    )
    let cursor = field(cli(["incidents"]), "cursor")
    boot(pin, env, store, 361000L, 11)
    let history = cli(["incidents"])
    guard history
      is {
        "incidents": [
          {
            "object": "tailscale",
            "id": String(id),
            "job": String(job),
            "resolved": Null,
            "reason": "unavailable",
            ..
          },
        ],
        ..
      } else {
      fail(history.stringify())
    }
    assert_eq(cli(["inspect", "--incident", id]), history)
    assert_true(
      cli(["changes", "--kind", "incident", "--since", cursor])
      is { "changes": [{ "from": Null, .. }], .. },
    )
    // Interrupt after the event commits, before jobs.finish. A new runner
    // must replay that answer, without another event or failure.
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE jobs SET status='running',lease_until=0,answer=NULL WHERE id=?",
        [Text(job)],
      )
    })
    |> ignore
    boot(pin, env, store, 601000L, 13)
    assert_eq(@jobs.events(store, job, 0L).0.length(), 1)
    assert_true(
      cli(["service", "status"])
      is {
        "checks": [
          { "due": 661000, .. },
          { "paused": True, "failures": 3, .. },
          _,
        ],
        ..
      },
    )
    let retry = ["recover", id]
    let preview = cli(["service", ..retry, "--dry-run"])
    assert_true(preview is { "changed": True, "undo": Null, .. })
    assert_eq(apply_service(exe, env, retry), preview)
    assert_true(cli(["service", ..retry]) is { "changed": False, .. })
    boot(pin, env, store, 602000L, 15)
    assert_true(
      cli(["incidents"]) is { "incidents": [{ "resolved": Null, .. }], .. },
    )
    @fs.write_text(
      tool,
      good.replace(old="\"Online\":false", new="\"Online\":true"),
    )
    let before = field(cli(["incidents"]), "cursor")
    apply_service(exe, env, retry) |> ignore
    boot(pin, env, store, 603000L, 17)
    assert_true(
      cli([
        "network", "history", "net-a/peer", "--from-ms", "603000", "--to-ms", "603001",
        "--path", "direct",
      ])
      is { "summary": { "sent": 1, .. }, .. },
    )
    assert_true(
      cli(["service", "status"])
      is {
        "checks": [
          _,
          { "paused": False, "failures": 0, "result": "running", .. },
          { "object": "network", "due": 663000, .. },
        ],
        ..
      },
    )
    assert_true(cli(["service", ..retry]) is { "changed": False, .. })
    assert_true(
      cli(["changes", "--kind", "incident", "--since", before])
      is { "changes": [{ "to": { "resolved": 603000, .. }, .. }], .. },
    )
    let (code, _) = streamed(
      [
        "--db", db, "changes", "--since", cursor, "--kind", "incident", "--follow",
      ],
      (feed, out) => {
        feed.close()
        assert_true(
          @json.parse(next_line(out))
          is { "event": { "to": { "resolved": Null, .. }, .. }, .. },
        )
        assert_true(
          @json.parse(next_line(out))
          is { "event": { "to": { "resolved": 603000, .. }, .. }, .. },
        )
        out.close()
        store.write(dry_run=false, tx => {
          tx.change(kind="incident", id="end", from=None, to=Some(true))
        })
        |> ignore
      },
    )
    assert_eq(code, 13)
    let dump = cli(["db", "export"]).stringify()
    assert_false(dump.contains("private-error"))
    assert_true(
      @operators.audited(store).any(a => a.request.contains("unavailable")),
    )
  })
}

///|
async test "only an idle upgrade with rollback may replace a pinned service" {
  service_fixture("Linux", (exe, root, env) => {
    async fn cli(args : Array[String], code : Int32) {
      invoke(exe, env, ["service", ..args], code~)
    }
    let current = field(apply_service(exe, env, ["install"]), "build")
    let bin = root + "/.local/share/dockhand/bin/dockhand-"
    let unit = root + "/.config/systemd/user/org.dockhand.scheduler.service"
    let original = @fs.read_text(unit)
    assert_true(
      original.contains("Restart=always") &&
      original.contains("service run --db"),
    )
    let old = original.replace(old=current, new="old")
    @fs.write_text(unit, old)
    @fs.remove(bin + current)
    let store = jobs_store(root + "/.local/share/dockhand/dockhand.db")
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute("UPDATE daemon SET build='old'", [])
    })
    |> ignore
    let writes = @fs.read_text(root + "/writes")
    let blocked = cli(["upgrade", "--dry-run"], 18)
    assert_true(field(blocked, "error").contains("rollback"))
    @fs.write_text(
      bin + "old",
      "#!/bin/sh\n[ \"$1\" = --version ] || exit 4\necho dockhand old\n",
      permission=0o700,
    )
    cli(["upgrade", "--dry-run"], 18) |> ignore
    @fs.write_text(
      bin + "old",
      "#!/bin/sh\nif [ \"$1\" = --version ]; then echo dockhand old; else echo '{\"service\":\"status\",\"build\":\"old\"}'; fi\n",
      permission=0o700,
    )
    let stale = cli(["upgrade"], 0)
    let id = @jobs.queue(store, ToJson::to_json(@core.Request::Doctor))
    cli(["upgrade", "--confirm", field(stale, "plan_id")], 18) |> ignore
    assert_eq(@fs.read_text(root + "/writes"), writes)
    @jobs.cancel(store, id) |> ignore
    @fs.write_text(root + "/fail", "")
    let failure = apply_service(exe, env, ["upgrade"], code=18)
    assert_true(field(failure, "error").contains("rolled_back"))
    assert_eq(@fs.read_text(unit), old)
    assert_true(
      cli(["status"], 0) is { "state": "running", "build": "old", .. },
    )
    @fs.write_text(root + "/fail-always", "")
    let incomplete = apply_service(exe, env, ["upgrade"], code=18)
    assert_true(field(incomplete, "error").contains("incomplete"))
    assert_true(
      cli(["status"], 0) is { "pending": "upgrade", "build": "old", .. },
    )
    @fs.remove(root + "/fail-always")
    let plan = cli(["upgrade", "--dry-run"], 0)
    assert_true(plan is { "policy": "idle_rollback", "undo": Null, .. })
    assert_eq(apply_service(exe, env, ["upgrade"]), plan)
    assert_true(cli(["status"], 0) is { "pending": "", "state": "running", .. })
    assert_eq(@fs.read_text(unit), original)
    assert_false(@fs.exists(bin + "old"))
    assert_true(cli(["upgrade"], 0) is { "changed": False, .. })
    @fs.write_text(unit, "foreign")
    cli(["uninstall"], 18) |> ignore
    assert_eq(@fs.read_text(unit), "foreign")
  })
}

///|
async test "served service plans reject another credential and stale approval" {
  with_served(s => {
    let viewer = credential(s.here[1], "guest", "viewer")
    let via = ["--server", s.url, ..s.access, "service"]
    let plan = reviewed_command([..via, "install"])
    let id = plan.last().unwrap()
    assert_eq(
      ran([
        "--server",
        s.url,
        "@credential",
        viewer,
        "service",
        "install",
        "--confirm",
        id,
      ]).0,
      28,
    )
    assert_true(
      answered([..via, "status"])
      is { "desired": "absent", "state": "stopped", .. },
    )
    let competing = reviewed_command([..via, "install"])
    assert_true(answered(plan) is { "changed": True, .. })
    assert_eq(ran(competing).0, 32)
    assert_true(
      answered([..via, "status"])
      is { "desired": "running", "state": "running", .. },
    )
    assert_true(
      answered(reviewed_command([..via, "uninstall"]))
      is { "changed": True, .. },
    )
  })
}

///|
async test "a process killed during a transient outage resumes its leased check after reboot" {
  service_fixture("Darwin", (exe, root, env) => {
    apply_service(exe, env, ["install"]) |> ignore
    let unit = @fs.read_text(
      root + "/Library/LaunchAgents/org.dockhand.scheduler.plist",
    )
    assert_true(
      unit.contains("<key>KeepAlive</key><true/>") &&
      unit.contains("<string>run</string>"),
    )
    let db = root + "/.local/share/dockhand/dockhand.db"
    let store = jobs_store(db)
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute("INSERT INTO store_config VALUES('job_clock_ms',100)", [])
    })
    |> ignore
    let tool = root + "/tailscale"
    let good = @fs.read_text(tool)
    @fs.write_text(
      tool, "#!/bin/sh\ntouch \"$HOME/started\"\nexec /bin/sleep 2\n",
    )
    @async.with_task_group(group => {
      let process = @process.spawn(
        group,
        exe,
        ["service", "run"],
        inherit_env=false,
        extra_env=env,
        stdin=Empty,
        stdout=Discard,
        stderr=Discard,
        accepted_exit_code=_ => true,
      )
      for i = 0; !@fs.exists(root + "/started"); i = i + 1 {
        if i == 200 {
          fail("probe did not start")
        }
        @async.sleep(20)
      }
      terminate(process.pid)
      ended(process, "service run") |> ignore
    })
    let jobs = @jobs.list(store)
    assert_eq(jobs.length(), 3)
    let interrupted = jobs[1]
    assert_eq(interrupted.status, "running")
    @fs.write_text(tool, good)
    boot(exe, env, store, 11000L, 3)
    assert_true(
      @jobs.state(store, interrupted.id).answer
      is Some({ "result": "running", "failures": 0, .. }),
    )
    assert_eq(@jobs.events(store, interrupted.id, 0L).0.length(), 1)
  })
}

///|
async test "an interrupted upgrade reserves the queue until the owner retries" {
  service_fixture("Linux", (exe, root, env) => {
    apply_service(exe, env, ["install"]) |> ignore
    let store = jobs_store(root + "/.local/share/dockhand/dockhand.db")
    defer store.close()
    // Interrupt after activation and before recording verification.
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE daemon SET pending='upgrade',candidate=build,revision=revision+1",
        [],
      )
    })
    |> ignore
    let preflight = ["preflight", "during", "--dry-run"]
    invoke(exe, env, preflight, code=18) |> ignore
    assert_true(@jobs.list(store).is_empty())
    assert_true(
      invoke(exe, env, ["service", "status"]) is { "pending": "upgrade", .. },
    )
    assert_true(apply_service(exe, env, ["upgrade"]) is { "changed": True, .. })
    assert_true(invoke(exe, env, preflight) is { "changed": True, .. })
  })
}

///|
async test "a transient API failure clears automatically without manager writes" {
  service_fixture("Linux", (exe, root, env) => {
    apply_service(exe, env, ["install"]) |> ignore
    let writes = @fs.read_text(root + "/writes")
    let store = jobs_store(root + "/.local/share/dockhand/dockhand.db")
    defer store.close()
    let tool = root + "/rex"
    let good = @fs.read_text(tool)
    @fs.write_text(tool, "#!/bin/sh\nexit 1\n")
    boot(exe, env, store, 100L, 3)
    assert_true(
      invoke(exe, env, ["service", "status"])
      is { "checks": [{ "failures": 1, .. }, { "failures": 0, .. }, _], .. },
    )
    @fs.write_text(tool, good)
    boot(exe, env, store, 120100L, 6)
    assert_true(
      invoke(exe, env, ["service", "status"])
      is { "checks": [{ "failures": 0, "due": 180100, .. }, _, _], .. },
    )
    assert_eq(writes, @fs.read_text(root + "/writes"))
    assert_true(invoke(exe, env, ["incidents"]) is { "incidents": [], .. })
  })
}

///|
async test "adding the scheduler preserves rollback archives from schema four" {
  with_store(db => {
    let previous = @db.open(db, migrations=@core.migrations[:4].to_owned())
    previous.write(dry_run=false, tx => {
      tx.execute("INSERT INTO rollbacks VALUES('review','retained')", [])
    })
    |> ignore
    previous.close()
    let args = ["--db", db]
    assert_true(
      answered([..args, "service", "status"])
      is { "desired": "absent", "checks": [_, _, _], .. },
    )
    assert_true(
      answered([..args, "db", "export"])
      is {
        "version": 14,
        "tables": {
          "rollbacks": [{ "plan": "review", "archive": "retained", .. }],
          ..
        },
        ..
      },
    )
  })
}
