///|
async test "history limits detail to the newest 500 events but counts the full window" {
  with_store(db => {
    let store = jobs_store(db)
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute(
        (
          #|WITH RECURSIVE times(t) AS (SELECT 1 UNION ALL SELECT t+1 FROM times WHERE t<501)
          #|INSERT INTO network_events SELECT t,'local','rex','none',
          #|  CASE t%2 WHEN 0 THEN 'running' ELSE 'stopped' END FROM times
        ),
        [],
      )
    })
    |> ignore
    let result = answered([
      "--db", db, "network", "history", "local", "--from-ms", "0", "--to-ms", "502",
      "--view", "events",
    ])
    guard result
      is {
        "truncated": True,
        "summary": { "events": 501, .. },
        "rows": Array(rows),
        ..
      } else {
      fail("expected a full event summary and a truncated page")
    }
    assert_eq(rows.length(), 500)
    assert_true(rows[0] is { "at_ms": 501, .. })
    assert_true(rows[499] is { "at_ms": 2, .. })
  })
}

///|
async test "an empty history has no loss, latency or throughput denominator" {
  with_store(db => {
    let result = answered([
      "--db", db, "network", "history", "all", "--from-ms", "0", "--to-ms", "60000",
    ])
    assert_true(
      result
      is {
        "rows": [],
        "summary": {
          "samples": 0,
          "loss": Null,
          "mean_ms": Null,
          "bytes_per_second": Null,
          ..
        },
        "cursor": "0",
        ..
      },
      msg=result.stringify(),
    )
  })
}

///|
async test "patrol samples current minutes and probe windows once across boots and thirty days" {
  service_fixture("Linux", (exe, root, env) => {
    apply_service(exe, env, ["install"]) |> ignore
    let db = root + "/.local/share/dockhand/dockhand.db"
    let store = jobs_store(db)
    defer store.close()
    let tool = root + "/tailscale"
    @fs.write_text(
      tool,
      @fs.read_text(tool).replace(old="\"Online\":false", new="\"Online\":true"),
    )
    async fn history(node, stop, args : Array[String]) {
      invoke(
        exe,
        env,
        ["network", "history", node, "--from-ms", "0", "--to-ms", stop, ..args],
      )
    }
    boot(exe, env, store, 1000L, 3)
    let first = history("net-a/peer", "2000", [])
    assert_true(
      first
      is {
        "summary": { "samples": 2, "sent": 1, "loss": 0, "mean_ms": 12, .. },
        ..
      },
      msg=first.stringify(),
    )
    let machine = history("local", "2000", [])
    assert_true(
      machine
      is {
        "rows": [
          { "metric": "forwarding", "state": "enabled", .. },
          {
            "metric": "mapping",
            "state": "mapped",
            "detail": { "rex_udp": [4200], .. },
            ..
          },
          { "metric": "rex", "state": "running", .. },
          { "metric": "tailscale", "state": "running", .. },
        ],
        ..
      },
      msg=machine.stringify(),
    )
    // A committed checkpoint survives a lost runner without a second ping.
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE jobs SET status='running',lease_until=0,answer=NULL WHERE id=3",
        [],
      )
    })
    |> ignore
    boot(exe, env, store, 61000L, 6)
    assert_true(
      history("net-a/peer", "61001", [])
      is { "summary": { "samples": 3, "sent": 1, .. }, .. },
    )
    @fs.write_text(root + "/relay", "")
    boot(exe, env, store, 301000L, 9)
    @fs.write_text(root + "/lost", "")
    boot(exe, env, store, 601000L, 12)
    assert_eq(@fs.read_text(root + "/probes"), "ping\nping\nping\n")
    assert_false(@fs.exists(root + "/traffic"))
    let focus = history("net-a/peer", "301000", ["--compare-ms", "301000"])
    assert_true(
      focus
      is {
        "summary": { "mean_ms": 12, "sent": 1, .. },
        "comparison": {
          "summary": { "mean_ms": 60, "loss": 0.5, "sent": 2, .. },
          ..
        },
        ..
      },
      msg=focus.stringify(),
    )
    assert_true(
      history("net-a/peer", "601001", ["--path", "derp"])
      is { "rows": [{ "at_ms": 301000, "rtt_ms": 60, .. }], .. },
    )
    boot(exe, env, store, 2592061000L, 15)
    assert_eq(
      store.read(tx => {
        tx.query("SELECT min(at_ms) FROM samples", [])[0].int64(0)
      }),
      61000L,
    )
    // Discovery must ignore stored presence and history needs no working tool.
    @fs.write_text(tool, "#!/bin/sh\nexit 1\n")
    assert_true(invoke(exe, env, ["ls"]) is { "nodes": [], .. })
    let retained = history("net-a/peer", "2592061001", [])
    assert_true(
      retained
      is {
        "summary": { "samples": 7, "sent": 3, .. },
        "rows": [
          { "at_ms": 2592061000, .. },
          _,
          _,
          _,
          _,
          _,
          { "at_ms": 61000, .. },
        ],
        ..
      },
      msg=retained.stringify(),
    )
    let trend = history("net-a/peer", "3600000", ["--view", "hourly"])
    assert_true(
      trend
      is {
        "summary": {
          "samples": 7,
          "sent": 3,
          "lost": 1,
          "mean_ms": 36,
          "events": 4,
          ..
        },
        ..
      },
      msg=trend.stringify(),
    )
    let events = history("net-a/peer", "3600000", ["--view", "events"])
    assert_true(
      events
      is {
        "rows": [
          { "state": "lost", .. },
          { "path": "derp", .. },
          { "path": "direct", .. },
          { "state": "online", .. },
        ],
        ..
      },
      msg=events.stringify(),
    )
  })
}

///|
async test "only a confirmed throughput request spends the local budget once" {
  service_fixture("Linux", (exe, root, env) => {
    let request = ["network", "throughput", "net-a/peer", "--key", "once"]
    let preview = invoke(exe, env, [..request, "--dry-run"])
    assert_true(
      preview is { "changed": True, "undo": Null, "max_bytes": 1048576, .. },
    )
    let plan = invoke(exe, env, request)
    assert_false(@fs.exists(root + "/traffic"))
    let tool = root + "/tailscale"
    @fs.write_text(
      tool,
      @fs.read_text(tool).replace(old="\"Online\":false", new="\"Online\":true"),
    )
    let store = jobs_store(root + "/.local/share/dockhand/dockhand.db")
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute("INSERT INTO store_config VALUES('job_clock_ms',1000)", [])
    })
    |> ignore
    let run = invoke(exe, env, [..request, "--confirm", field(plan, "plan_id")])
    assert_true(
      run
      is {
        "changed": True,
        "state": "measured",
        "bytes_per_second": 2097152,
        ..
      },
      msg=run.stringify(),
    )
    assert_true(
      invoke(exe, env, request) is { "changed": False, "state": "measured", .. },
    )
    let again = ["network", "throughput", "net-a/peer", "--key", "next"]
    assert_true(
      invoke(exe, env, [..again, "--dry-run"], code=2)
      is { "error": String(msg), .. } &&
      msg.contains("3601000"),
    )
    assert_eq(@fs.read_text(root + "/traffic"), "-c 100.64.0.2 -n 1048576 -J\n")
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE store_config SET value=3601000 WHERE key='job_clock_ms'",
        [],
      )
    })
    |> ignore
    @fs.write_text(root + "/bad", "")
    let retry = invoke(exe, env, again)
    assert_true(
      invoke(exe, env, [..again, "--confirm", field(retry, "plan_id")])
      is { "changed": True, "state": "invalid", "bytes_per_second": Null, .. },
    )
    let data = invoke(exe, env, [
      "network", "history", "net-a/peer", "--from-ms", "0", "--to-ms", "3601001",
    ])
    assert_true(
      data
      is { "summary": { "samples": 2, "bytes_per_second": 2097152, .. }, .. },
      msg=data.stringify(),
    )
    let dump = invoke(exe, env, ["db", "export"]).stringify()
    assert_false(
      dump.contains("secret") ||
      dump.contains("private-error") ||
      dump.contains("100.64.0.2"),
    )
  })
}

///|
async test "history rejects ambiguous windows and network writes reject unscoped targets" {
  service_fixture("Darwin", (exe, root, env) => {
    for
      args in [
        ["history", "all", "--from-ms", "42", "--to-ms", "42"],
        [
          "history", "local", "--from-ms", "0", "--to-ms", "42000", "--view", "hourly",
        ],
        [
          "history", "test/n", "--from-ms", "0", "--to-ms", "1", "--path", "fake",
        ],
        [
          "history", "all", "--from-ms", "0", "--to-ms", "1", "--compare-ms", "9007199254740991",
        ],
        ["history", "all", "--from-ms", "0", "--to-ms", "1", "--side", "a"],
        ["throughput", "net/peer", "--key", "a", "--dry-run", "--confirm", "p"],
        ["throughput", "100.64.0.2", "--key", "a"],
        ["diagnose", "peer", "--dry-run"],
        ["replay", "-", "--view", "raw"],
      ] {
      let refusal = invoke(exe, env, ["network", ..args], code=2)
      assert_true(
        refusal
        is { "faults": [{ "code": "usage", "fix": String(fix), .. }], .. } &&
        fix.contains("--help"),
      )
    }
    assert_false(@fs.exists(root + "/traffic"))
  })
}

///|
async test "an interrupted transfer keeps the key and excludes a competing confirmation" {
  service_fixture("Linux", (exe, root, env) => {
    let tool = root + "/tailscale"
    @fs.write_text(
      tool,
      @fs.read_text(tool).replace(old="\"Online\":false", new="\"Online\":true"),
    )
    @fs.write_text(
      root + "/iperf3",
      "#!/bin/sh\necho started >> \"$HOME/traffic\"\nexec /bin/sleep 2\n",
    )
    let args = ["network", "throughput", "net-a/peer", "--key"]
    let go = [..args, "upload"]
    let other = [..args, "another"]
    let first = field(invoke(exe, env, go), "plan_id")
    let second = field(invoke(exe, env, other), "plan_id")
    @async.with_task_group(group => {
      let process = @process.spawn(
        group,
        exe,
        [..go, "--confirm", first],
        inherit_env=false,
        extra_env=env,
        stdin=Empty,
        stdout=Discard,
        stderr=Discard,
        accepted_exit_code=_ => true,
      )
      for i = 0; !@fs.exists(root + "/traffic"); i = i + 1 {
        if i == 200 {
          fail("transfer did not start")
        }
        @async.sleep(10)
      }
      assert_true(
        invoke(exe, env, [..other, "--confirm", second], code=2)
        is { "error": String(msg), .. } &&
        msg.contains("budget"),
      )
      terminate(process.pid)
      ended(process, "the transfer") |> ignore
    })
    assert_true(
      invoke(exe, env, go) is { "changed": False, "state": "reserved", .. },
    )
    assert_eq(@fs.read_text(root + "/traffic"), "started\n")
  })
}

///|
async test "patrol rotates its four probe slots across online peers" {
  service_fixture("Linux", (exe, root, env) => {
    apply_service(exe, env, ["install"]) |> ignore
    let store = jobs_store(root + "/.local/share/dockhand/dockhand.db")
    defer store.close()
    let peers = [2, 3, 4, 5, 6]
      .map(i => {
        "\"k\{i}\":{\"ID\":\"n\{i}\",\"Online\":true,\"TailscaleIPs\":[\"100.64.0.\{i}\"]}"
      })
      .join(",")
    let status = "{\"BackendState\":\"Running\",\"CurrentTailnet\":{\"StableID\":\"net\"},\"Self\":{\"ID\":\"self\",\"Online\":true},\"Peer\":{\{peers}}}"
    @fs.write_text(
      root + "/tailscale",
      "#!/bin/sh\nif [ \"$1\" = status ]; then echo '\{status}'; else echo \"$5\" >> \"$HOME/probes\"; exit 1; fi\n",
    )
    boot(exe, env, store, 0L, 3)
    boot(exe, env, store, 300000L, 6)
    let ips = @fs.read_text(root + "/probes").split("\n").collect()
    assert_eq(ips, [
      "100.64.0.2", "100.64.0.3", "100.64.0.4", "100.64.0.5", "100.64.0.6", "100.64.0.2",
      "100.64.0.3", "100.64.0.4", "",
    ])
    let result = invoke(exe, env, [
      "network", "history", "all", "--from-ms", "0", "--to-ms", "300001", "--path",
      "unknown",
    ])
    assert_true(
      result is { "summary": { "samples": 8, "sent": 0, "loss": Null, .. }, .. },
    )
  })
}
