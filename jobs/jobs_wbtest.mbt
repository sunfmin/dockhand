// tide-cli skeleton 42, 48c2c2d92376d482: tide-cli upgrade rewrites this file while the hash matches the rest of it; delete this line to keep your edits.

///|
/// A store with the tables of jobs, in a directory of its own, which `body`
/// uses and the test then removes.
async fn with_jobs(body : async (@db.Store) -> Unit) -> Unit {
  @scratch.with_dir("jobs", async fn(root) {
    let store = @db.open("\{root}/jobs.db", migrations=[], tables~)
    defer store.close()
    body(store)
  })
}

///|
/// Runs the job's steps `1` to `n`, recording in `log` each one whose body
/// ran, and answers `{"steps": n}`.
async fn steps(job : Job, n : Int32, log : Array[Int32]) -> Json {
  for i in 1..<=n {
    job.step("\{i}", () => log.push(i))
  }
  { "steps": Json::number(n.to_double()) }
}

///|
/// The job `id`'s lease set past, as its runner killed would leave it.
fn expire(store : @db.Store, id : String) -> Unit raise {
  store.write(dry_run=false, tx => {
    tx.execute("UPDATE jobs SET lease_until = 0 WHERE id = ?", [Text(id)])
  })
  |> ignore
}

///|
async test "a job is answered at once, queued, and its runner finishes it with its events kept" {
  with_jobs(store => {
    let id = queue(store, { "command": "tick" })
    let queued = state(store, id)
    assert_eq(
      (queued.status, queued.command),
      ("queued", { "command": "tick" }),
    )
    let log = []
    let ran = run(store, None, pid=1, (job, command) => {
      assert_eq(command, { "command": "tick" })
      job.emit({ "step": 1 })
      steps(job, 2, log)
    })
    assert_eq((ran, log), ([id], [1, 2]))
    let done = state(store, id)
    assert_eq((done.status, done.answer), ("done", Some({ "steps": 2 })))
    assert_eq(events(store, id, 0L).0, [{ "step": 1 }])
    assert_eq(list(store).map(job => job.id), [id])
    assert_true(ToJson::to_json(done).stringify().contains("\"answer\":"))
  })
}

///|
async test "a job past its lease reads lost with no runner to notice and is taken on after its last step done" {
  with_jobs(store => {
    let id = queue(store, { "command": "tick" })
    guard claim(store, Some(id), 1, 4) is Some(_) else { fail("not taken") }
    let job = { store, id, }
    let log = []
    job.step("1", () => log.push(1))
    // The runner is killed in step 2, before it is checkpointed.
    job.step("2", () => fail("killed")) catch {
      _ => ()
    }
    assert_eq(state(store, id).status, "running")
    expire(store, id)
    assert_eq(state(store, id).status, "lost")
    assert_eq(requeue(store, id).status, "queued")
    let ran = run(store, None, pid=2, (job, _) => steps(job, 3, log))
    assert_eq((ran, log), ([id], [1, 2, 3]))
    assert_eq(state(store, id).status, "done")
    // A job that is not lost is not resumed.
    let refused = try {
      requeue(store, id) |> ignore
      false
    } catch {
      NotLost(status="done", ..) => true
      _ => false
    }
    assert_true(refused)
  })
}

///|
async test "a lease is beaten only by the runner that holds it" {
  with_jobs(store => {
    let id = queue(store, { "command": "tick" })
    guard claim(store, Some(id), 1, 4) is Some(_) else { fail("not taken") }
    expire(store, id)
    beat(store, id, 2)
    assert_eq(state(store, id).status, "lost")
    beat(store, id, 1)
    assert_eq(state(store, id).status, "running")
  })
}

///|
async test "a job lost in a step that cannot be repeated fails, saying which" {
  with_jobs(store => {
    let id = queue(store, { "command": "pay" })
    guard claim(store, Some(id), 1, 4) is Some(_) else { fail("not taken") }
    { store, id, }.step("pay", () => fail("killed"), repeatable=false) catch {
      _ => ()
    }
    expire(store, id)
    assert_eq(requeue_lost(store), [id])
    let paid = []
    run(store, None, pid=2, (job, _) => {
      job.step("pay", () => paid.push(1), repeatable=false)
      {}
    })
    |> ignore
    let failed = state(store, id)
    assert_eq(
      (failed.status, failed.why, paid),
      ("failed", Some("lost in the step `pay`, which cannot be repeated"), []),
    )
  })
}

///|
async test "a canceled job never runs queued, and stops at its next step running" {
  with_jobs(store => {
    let queued = queue(store, {})
    assert_eq(cancel(store, queued).status, "canceled")
    assert_eq(run(store, Some(queued), pid=1, (_, _) => {}), [])
    let id = queue(store, {})
    let log = []
    run(store, Some(id), pid=1, (job, _) => {
      job.step("1", () => {
        log.push(1)
        cancel(store, job.id) |> ignore
      })
      steps(job, 2, log)
    })
    |> ignore
    assert_eq((state(store, id).status, log), ("canceled", [1]))
    // An ended job is not canceled again, and no job is no job.
    assert_eq(cancel(store, queued).status, "canceled")
    let missing = try {
      state(store, "99") |> ignore
      false
    } catch {
      NoJob("99") => true
      _ => false
    }
    assert_true(missing)
  })
}

///|
async test "at most the configured number of jobs run at once; the rest stay queued" {
  with_jobs(store => {
    limit(store, 1)
    let first = queue(store, {})
    let second = queue(store, {})
    guard claim(store, Some(first), 1, capacity(store)) is Some(_) else {
      fail("not taken")
    }
    assert_eq(run(store, Some(second), pid=2, (_, _) => {}), [])
    assert_eq(state(store, second).status, "queued")
    // Half the cores, at least one, when the config holds 0.
    limit(store, 0)
    assert_true(capacity(store) >= 1)
  })
}

///|
/// Waits, 20 ms at a time and 5 s at most, until `ready` holds, failing
/// naming `what` if it never does.
async fn until(what : String, ready : async () -> Bool) -> Unit {
  for tries = 0; tries < 250; tries = tries + 1 {
    if ready() {
      return
    }
    @async.sleep(20)
  }
  fail("never: \{what}")
}

///|
/// Whether the process `pid` is there to signal.
#cfg(not(platform="windows"))
async fn alive(pid : String) -> Bool {
  @process.run("kill", ["-0", pid], stderr=Discard, accepted_exit_code=_ => true).exit_code ==
  0
}

///|
// Only POSIX exposes the process group and controlling terminal via ps.
#cfg(not(platform="windows"))
async test "a runner spawned by a caller that kills its own process group outlives it, in a session of its own, until canceled" {
  @scratch.with_dir("jobs", async fn(root) {
    // A runner that writes its pid, then runs until it is canceled.
    let (pid_file, canceled) = ("\{root}/pid", "\{root}/canceled")
    let (program, argv) = spawning("/bin/sh", [
      "-c", "echo $$ > \"$1\"; until [ -e \"$2\" ]; do sleep 0.02; done", "runner",
      pid_file, canceled,
    ])
    // An agent's tool command: the caller in a process group of its own,
    // killed whole once it returns.
    @process.run(
      "perl",
      ["-e", "setpgrp(0, 0); system(@ARGV); kill 'KILL', -$$", program, ..argv],
      stdin=Empty,
      stdout=Discard,
      stderr=Discard,
      accepted_exit_code=_ => true,
    )
    |> ignore
    until("the runner wrote its pid", async fn() {
      @fs.exists(pid_file) && @fs.read_text(pid_file).trim() != ""
    })
    let pid = @fs.read_text(pid_file).trim().to_owned()
    // Its runner leads a session of its own, with no terminal: the group's
    // kill missed it, and no terminal's hangup reaches it.
    let ps = @process.run(
      "ps",
      ["-o", "pgid=,tty=", "-p", pid],
      stdout=Collect,
      accepted_exit_code=_ => true,
    )
    let fields = ps
      .stdout_text()
      .trim()
      .split(" ")
      .filter(f => f != "")
      .to_array()
    assert_true(
      fields is [group, "?" | "??"] && group == pid,
      msg="runner \{pid}: \{ps.stdout_text()}",
    )
    // Canceled, it ends.
    @fs.write_text(canceled, "")
    until("runner \{pid} gone", async fn() { !alive(pid) })
  })
}

///|
async test "spawn returns once its runner is started, and the runner runs" {
  @scratch.with_dir("jobs", async fn(root) {
    let ran = "\{root}/ran"
    spawn("/bin/sh", ["-c", "touch \"$1\"", "runner", ran])
    until("the runner ran", async fn() { @fs.exists(ran) })
  })
}

///|
async test "a runner whose spawning program cannot be run is refused naming that program" {
  let refused = try {
    launch("no-such-perl-tide-cli", ["-e", "exit 0"])
    None
  } catch {
    Unspawned(program~, why~) => Some((program, why != ""))
    error => fail("not Unspawned: \{error}")
  }
  assert_eq(refused, Some(("no-such-perl-tide-cli", true)))
}
