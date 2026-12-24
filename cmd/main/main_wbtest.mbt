///|
/// Share only the executable path within this test process. A new run
/// asks moon to build again, including when testing a mutant.
let built_path : Ref[String?] = Ref(None)

///|
let build_lock : @async.Mutex = @async.Mutex()

///|
async fn binary() -> String {
  build_lock.acquire()
  defer build_lock.release()
  if built_path.val is Some(path) {
    return path
  }
  let built = @process.run(
    "moon",
    ["build", "--target", "native", "cmd/main"],
    stdout=Collect,
    stderr=Collect,
  )
  let path = built
    .stdout_text()
    .split("\n")
    .filter_map(line => {
      let line = line.trim()
      if line.has_suffix("main.exe") {
        line.split(" ").to_array().last().map(path => path.to_owned())
      } else {
        None
      }
    })
  guard path.next() is Some(path) else {
    fail("`moon build` named no main.exe: \{built.stdout_text()}")
  }
  built_path.val = Some(path)
  path
}

///|
/// Stand-ins run in a private home. Test credentials travel only through
/// the child environment, never through the command line.
async fn fixture(
  root : String,
  args : Array[String],
  tools~ : Bool = true,
) -> (Array[String], Map[String, String]) {
  let env : Map[String, String] = { "HOME": root, "TMPDIR": root, "PATH": root }
  let argv = []
  let mut field = false
  for arg in args {
    if field {
      env["DOCKHAND_OPERATOR_TOKEN"] = arg
      field = false
    } else if arg == "@credential" {
      field = true
    } else {
      argv.push(arg)
    }
  }
  // An authenticated loopback client needs neither optokens nor local
  // probes. The server has its own home and runs the host tools there.
  if !tools ||
    (
      argv is ["--server", url, ..] &&
      url.has_prefix("http://127.0.0.1:") &&
      env.contains("DOCKHAND_OPERATOR_TOKEN")
    ) {
    return (argv, env)
  }
  env["PATH"] = "\{root}:/usr/bin:/bin"
  local_tools(root)
  managers(root, "Linux")
  if args.last() == Some("report") {
    vitals(root)
  }
  let fake = @fs.read_text("tests/fake/tailscale")
  @fs.write_text(
    "\{root}/tailscale",
    fake.replace(
      old="#!/bin/sh",
      new="#!/bin/sh\nif [ \"$1\" = --help ]; then exit 0; fi",
    ),
  )
  (argv, env)
}

///|
/// What the real binary answers `args`: its exit code, stdout and stderr.
/// `exe` is the binary already built, when a test has it.
async fn run(
  args : Array[String],
  exe? : String,
  tools~ : Bool = true,
) -> (Int32, String, String) {
  let exe = match exe {
    Some(exe) => exe
    None => binary()
  }
  let root = @tempdir.make("dockhand-client-")
  defer @fs.remove(root, recursive=true)
  let (argv, env) = fixture(root, args, tools~)
  let ran = @process.run(
    exe,
    argv,
    inherit_env=false,
    extra_env=env,
    stdin=Empty,
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
async test "doctor finds missing dependencies and names fixes without creating a store" {
  let root = @tempdir.make("dockhand-doctor-")
  defer @fs.remove(root, recursive=true)
  let exe = binary()
  async fn check() -> FixedArray[@core.Finding] {
    let result = @process.run(
      exe,
      ["doctor"],
      inherit_env=false,
      extra_env={ "HOME": root, "PATH": root },
      stdout=Collect,
      stderr=Collect,
    )
    assert_eq((result.exit_code, result.stderr_text()), (0, ""))
    let answer : @core.Answer = @json.from_json(
      @json.parse(result.stdout_text()),
    )
    guard answer is Doctor(findings~) else { fail("expected findings") }
    findings
  }
  let missing = check()
  assert_eq(missing.length(), 3)
  for i, name in ["tailscale", "rex", "optokens"] {
    assert_true(
      missing[i].finding.contains(name) && missing[i].fix.contains(name),
    )
    @fs.write_text("\{root}/\{name}", "#!/bin/sh\nexit 0\n", permission=0o700)
  }
  assert_true(check().any(f => f.finding.contains("tailscale invalid")))
  assert_false(@fs.exists("\{root}/.local"))
}

///|
async test "--version names the binary and its stamped version" {
  let (code, out, err) = run(["--version"], tools=false)
  assert_eq((code, err), (0, ""))
  assert_true(out.has_prefix("\{@core.binary} 0.1.0"), msg=out)
}

///|
let test_manual : Manual = manual()

///|
async test "--help answers the manual's index" {
  let (code, out, err) = run(["--help"], tools=false)
  assert_eq((code, err), (0, ""))
  assert_eq(out, test_manual.help.index())
}

///|
async test "a command there is not is refused: usage, exit 2" {
  let (code, out, err) = run(["nosuch"], tools=false)
  assert_eq((code, err), (2, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail("not one fault: \{out}")
  }
  assert_eq(faults[0].code, Usage)
  assert_eq(
    faults[0].fix,
    "run `\{@core.binary} --help`, then the command with what it takes",
  )
}

///|
test "the manual is whole" {
  @help.check(test_manual.help)
}

///|
test "help covers slow-host report, local remote runs and network target formats" {
  let index = test_manual.help.index()
  assert_true(index.contains("complete manual"))
  assert_true(index.contains("CPU, memory, disk, pressure"))
  let ops = test_manual.help.topic_help("operations")
  assert_true(ops.contains("dockhand report"))
  assert_true(ops.contains("SSH session"))
  assert_true(ops.contains("dockhand service status"))
  assert_true(ops.contains("tailnet/node"))
  let net = test_manual.help.command_help("network")
  assert_true(net.contains("Full tailnet/node host ID from ls for throughput"))
  assert_true(net.contains("empty rows when stopped"))
}

///|
test "help explains Mac privacy/TCC, Screen Sharing and unlock automation boundaries upfront" {
  let index = test_manual.help.index()
  assert_true(index.contains("never auto-approves macOS privacy/TCC"))
  assert_true(index.contains("AXPress"))
  assert_true(index.contains("view-only"))
  let mac = test_manual.help.command_help("mac")
  let lead = mac[:2600].to_owned()
  for
    term in [
      "Scope and subcommands", "dockhand mac desktop status", "dockhand mac permission",
      "dockhand mac settings handoff", "dockhand mac settings open", "AXPress", "dockhand mac settings diagnose",
      "com.apple.screensharing", "SystemPolicyAllFiles", "never Screen Recording",
      "--login-once", "--unlock-once", "TCC.db",
    ] {
    assert_true(lead.contains(term), msg=term)
  }
  let here = test_manual.help.command_help("here")
  assert_true(here.contains("never clicks UI or approves privacy/TCC prompts"))
  assert_true(
    here.contains(
      "Neither --login-once nor --unlock-once clicks UI buttons, drags apps",
    ),
  )
}

///|
/// A directory of its own for one test, which `body` uses and the test then
/// removes, given the path of a store in it.
async fn with_store(body : async (String) -> Unit) -> Unit {
  let root = @tempdir.make("dockhand-db-")
  defer @fs.remove(root, recursive=true)
  body("\{root}/dockhand.db")
}

///|
/// A write of the thing `id` to the store at `db`, recording its change.
async fn changed(db : String, id : String) -> Unit {
  let store = @db.open(db, migrations=@core.migrations)
  defer store.close()
  store.write(dry_run=false, tx => {
    tx.change(kind="thing", id~, from=None, to=Some(Json::string(id)))
  })
  |> ignore
}

///|
async test "changes --since a cursor answers each change after it once, and db export the store" {
  with_store(db => {
    changed(db, "a")
    let (code, out, err) = run(["changes", "--db", db])
    assert_eq((code, err), (0, ""))
    let answer : @core.Answer = @json.from_json(@json.parse(out))
    guard answer is Changes(changes~, cursor~) && changes.length() == 1 else {
      fail(out)
    }
    changed(db, "b")
    let (_, out, _) = run(["changes", "--db", db, "--since", cursor])
    let after : @core.Answer = @json.from_json(@json.parse(out))
    guard after is Changes(changes~, ..) &&
      changes.length() == 1 &&
      changes[0].contains("\"id\":\"b\"") else {
      fail(out)
    }
    let page = answered([
      "changes", "--db", db, "--limit", "1", "--kind", "thing",
    ])
    assert_eq(field(page, "cursor"), cursor)
    assert_eq(answered(["changes", "--db", db, "--kind", "absent"]), {
      "changes": [],
      "cursor": "2",
    })
    assert_eq(run(["changes", "--db", db, "--limit", "0"]).0, 2)
    let (code, out, _) = run(["db", "export", "--db", db])
    assert_eq(code, 0)
    assert_true(out.contains("\"tables\":{"), msg=out)
  })
}

///|
async test "a store at a newer version is refused store_newer, exit 4, and not written" {
  with_store(db => {
    @db.open(db, migrations=[..@core.migrations, "SELECT 1"]).close()
    let before = @fs.read_binary(db)
    let (code, out, _) = run(["changes", "--db", db])
    assert_eq(code, 4)
    let answer : @core.Answer = @json.from_json(@json.parse(out))
    guard answer is Refused(faults~, ..) else { fail(out) }
    assert_eq(faults[0].code, StoreNewer)
    assert_eq(@fs.read_binary(db), before)
  })
}

///|
async test "a --since older than the retention is refused cursor_expired, exit 5" {
  with_store(db => {
    changed(db, "a")
    let store = @db.open(db, migrations=@core.migrations)
    store.write(dry_run=false, tx => {
      tx.execute(
        "UPDATE store_config SET value = 0 WHERE key = 'retention_seconds'",
        [],
      )
    })
    |> ignore
    store.close()
    // This write prunes the change before it.
    changed(db, "b")
    let (code, out, _) = run(["changes", "--db", db, "--since", "0"])
    assert_eq(code, 5)
    assert_true(out.contains("\"code\":\"cursor_expired\""), msg=out)
  })
}

///|
async test "a store that cannot be opened is refused bad_store; a cursor not handed out, usage" {
  let (code, out, _) = run(["db", "export", "--db", "/dev/null/dockhand.db"])
  assert_eq(code, 3)
  assert_true(out.contains("\"code\":\"bad_store\""), msg=out)
  with_store(db => {
    assert_eq(run(["changes", "--db", db, "--since", "x"]).0, 2)
    assert_eq(run(["db", "nosuch", "--db", db]).0, 2)
  })
}

///|
/// The binary run on `args`, its stdin fed and its stdout read by `body` as
/// it runs, which closes each when it is done with it: its exit code and
/// its stderr once it ends.
async fn streamed(
  args : Array[String],
  body : async (@process.WriteToProcess, @process.ReadFromProcess) -> Unit,
) -> (Int32, String) {
  let root = @tempdir.make("dockhand-stream-")
  defer @fs.remove(root, recursive=true)
  let exe = binary()
  let (argv, env) = fixture(root, args)
  let (input, feed) = @process.write_to_process()
  let (out, written) = @process.read_from_process()
  let code = Ref(0)
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      exe,
      argv,
      inherit_env=false,
      extra_env=env,
      stdin=Shared(input),
      stdout=Shared(written),
      stderr=ToFile("\{root}/err.log"),
      accepted_exit_code=_ => true,
    )
    input.close()
    written.close()
    body(feed, out)
    code.val = ended(process, args.join(" "))
  })
  (code.val, @fs.read_text("\{root}/err.log"))
}

///|
/// The next line `out` holds, without its newline.
async fn next_line(out : @process.ReadFromProcess) -> String {
  guard out.read_until(b"\n") is Some(line) else { fail("no line") }
  @utf8.decode(line)
}

///|
/// Read changes across commits, then disconnect before the next one.
async fn follows(db : String, via : Array[String]) -> Unit {
  let (code, err) = streamed([..via, "changes", "--follow"], (feed, out) => {
    feed.close()
    changed(db, "a")
    let mut first = next_line(out)
    // Issuing a fixture credential can precede this change.
    while !first.contains("\"kind\":\"thing\"") {
      first = next_line(out)
    }
    assert_true(first.has_prefix("{\"event\":{"), msg=first)
    assert_true(first.contains("\"id\":\"a\""), msg=first)
    changed(db, "b")
    assert_true(next_line(out).contains("\"id\":\"b\""))
    out.close()
    changed(db, "c")
  })
  assert_eq((code, err), (13, ""))
}

///|
async test "changes --follow prints each change as its write commits, until its reader closes it" {
  with_store(db => follows(db, ["--db", db]))
}

///|
/// A fixture store with the job runtime.
async fn jobs_store(db : String) -> @db.Store {
  @db.open(db, migrations=@core.migrations, tables=@jobs.tables)
}

///|
/// What the binary answers `args`, exit 0 and nothing on stderr, as JSON.
async fn answered(args : Array[String]) -> Json {
  let (code, out, err) = run(args)
  assert_eq((code, err), (0, ""), msg=out)
  @json.parse(out)
}

///|
/// The id of the job `answer` says was queued, answered at once.
fn queued_id(answer : Json) -> String raise {
  guard answer is Object(fields) &&
    fields.get("job") is Some(String(id)) &&
    fields.get("status") is Some(String("queued")) else {
    fail("not a job queued: \{answer.stringify()}")
  }
  id
}

///|
/// The status `job show` answers for the job `id`.
async fn status(db : String, id : String) -> String {
  guard answered(["job", "show", id, "--db", db]) is Object(fields) &&
    fields.get("status") is Some(String(status)) else {
    fail("no status")
  }
  status
}

///|
async test "retry starts the original preflight after a crash before spawn" {
  with_store(db => {
    let store = jobs_store(db)
    defer store.close()
    // Leave a committed key and a queued job without a runner.
    let key = "interrupted"
    let id = @jobs.queue(
      store,
      ToJson::to_json(
        @core.Request::Preflight(key~, confirm=None, dry_run=false),
      ),
    )
    store.write(dry_run=false, tx => {
      tx.execute("INSERT INTO preflight(request_key,job) VALUES (?,?)", [
        Text(key),
        Text(id),
      ])
    })
    |> ignore
    assert_eq(
      answered(["--db", db, "preflight", key, "--wait", "--timeout", "5"]),
      { "findings": [] },
    )
    assert_eq(@jobs.state(store, id).status, "done")
    assert_eq(@jobs.list(store).length(), 1)
  })
}

///|
/// The refusal of `args` run with no perl on PATH to spawn a runner.
async fn unspawned(args : Array[String]) -> Unit {
  let (code, out, _) = run(args, tools=false)
  assert_eq(code, 37, msg=out)
  assert_eq(fault_code(@json.parse(out)), "no_runner")
  assert_true(out.contains("put `perl` on PATH"), msg=out)
}

///|
async test "a job whose runner cannot be spawned is refused no_runner and canceled, and its command runs again" {
  with_store(db => {
    let args = ["--db", db, "preflight", "again"]
    unspawned(reviewed_command(args))
    assert_eq(status(db, "1"), "canceled")
    let retried = reviewed_command(args)
    assert_eq(answered([..retried, "--wait", "--timeout", "10"]), {
      "findings": [],
    })
    assert_eq(status(db, "2"), "done")
    // A lost job resumed is queued too.
    let store = jobs_store(db)
    defer store.close()
    store.write(dry_run=false, tx => {
      tx.execute("UPDATE jobs SET status='running',lease_until=0 WHERE id=2", [])
    })
    |> ignore
    unspawned(reviewed_command(["--db", db, "job", "resume", "2"]))
    assert_eq(status(db, "2"), "canceled")
  })
}

///|
async test "serve started where no runner can be spawned is refused no_runner, each lost job canceled" {
  with_store(db => {
    let store = jobs_store(db)
    defer store.close()
    let ids = [1, 2].map(_ => {
      @jobs.queue(store, ToJson::to_json(@core.Request::Doctor))
    })
    store.write(dry_run=false, tx => {
      tx.execute("UPDATE jobs SET status='running',lease_until=0", [])
    })
    |> ignore
    unspawned(["serve", "--listen", "127.0.0.1:0", "--db", db])
    for id in ids {
      assert_eq(@jobs.state(store, id).status, "canceled")
    }
  })
}

///|
async test "preflight preview, retry and follow preserve a single intent and job" {
  with_store(db => {
    let root = @tempdir.make("dockhand-probe-")
    defer @fs.remove(root, recursive=true)
    let (_, env) = fixture(root, [])
    let exe = binary()
    let args = ["--db", db, "preflight", "once"]
    let dry = answered([..args, "--dry-run"])
    let before = answered(["db", "export", "--db", db])
    assert_eq(field(before, "cursor"), "0")
    assert_eq(answered(["job", "list", "--db", db]), { "jobs": [] })
    let launch = @process.run(
      exe,
      reviewed_command(args),
      inherit_env=false,
      extra_env=env,
      stdout=Collect,
    )
    let id = queued_id(@json.parse(launch.stdout_text()))
    assert_eq(field(dry, "job"), id)
    assert_eq(answered(["job", "wait", id, "--db", db, "--timeout", "10"]), {
      "findings": [],
    })
    assert_eq(status(db, id), "done")
    assert_eq(answered(args), { "job": Json::string(id), "changed": false })
    let (code, err) = streamed(["job", "follow", id, "--db", db], (feed, out) => {
      feed.close()
      for name in ["tailscale", "rex", "optokens"] {
        assert_eq(@json.parse(next_line(out)), {
          "event": { "dependency": Json::string(name), "ok": true },
        })
      }
      assert_eq(@json.parse(next_line(out)), { "findings": [] })
      out.close()
    })
    assert_eq((code, err), (0, ""))
    let after = answered(["db", "export", "--db", db])
    assert_eq(field(after, "cursor"), "1")
    assert_eq(answered(["changes", "--since", "1", "--db", db]), {
      "changes": [],
      "cursor": "1",
    })
    assert_eq(run(["job", "show", "99", "--db", db]).0, 15)
    assert_eq(run(["job", "show", "--db", db]).0, 2)
  })
}

///|
/// A `dockhand serve` started on a free loopback port, for one test.
struct Served {
  url : String
  pid : Int32
  /// Its stderr: one JSON line per request.
  err : String
  /// The arguments that reach the store it serves, for a local run.
  here : Array[String]
  /// The fixture arguments that inject the admin token.
  access : Array[String]
  /// The same token as a request's header line, empty without either.
  authorization : String
}

///|
/// A credential of `role` issued to `operator` in the store at `db`, as
/// `operator issue` issues one: its token.
async fn credential(db : String, operator : String, role : String) -> String {
  let store = @db.open(
    db,
    migrations=@core.migrations,
    tables=@operators.tables,
  )
  defer store.close()
  store.write(dry_run=false, tx => {
    @operators.issue(tx, operator~, role~, contact="")
  }).0.1
}

///|
/// Runs `body` against a `dockhand serve` of its own, started on a free
/// loopback port, and stops it after. Its first line, `{"serving": "<url>"}`,
/// is read as the process prints it: a caller waits for it.
async fn with_served(
  body : async (Served) -> Unit,
  setup? : async (String) -> Unit,
) -> Unit {
  with_store(db => served(["--db", db], body, setup?))
}

///|
/// Runs `body` against a `dockhand serve` given `here`, the arguments that
/// reach its store, and stops it after.
/// `body` is given the admin credential for the fixture.
async fn served(
  here : Array[String],
  body : async (Served) -> Unit,
  setup? : async (String) -> Unit,
) -> Unit {
  let root = @tempdir.make("dockhand-serve-")
  defer @fs.remove(root, recursive=true)
  let token = credential(here[1], "op1", "owner")
  let (_, env) = fixture(root, [])
  if setup is Some(prepare) {
    prepare(root)
  }
  let access = ["@credential", token]
  let authorization = "Authorization: Bearer \{token}\r\n"
  let exe = binary()
  let (out, written) = @process.read_from_process()
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      exe,
      ["serve", "--listen", "127.0.0.1:0", ..here],
      inherit_env=false,
      extra_env=env,
      stdout=Shared(written),
      stderr=ToFile("\{root}/err.log"),
      accepted_exit_code=_ => true,
    )
    written.close()
    guard out.read_until(b"\n") is Some(line) else {
      fail("serve printed no line")
    }
    guard @json.parse(@utf8.decode(line)) is Object(serving) &&
      serving.get("serving") is Some(String(url)) else {
      fail("not its serving line: \{@utf8.decode(line)}")
    }
    body({
      url,
      pid: process.pid,
      err: "\{root}/err.log",
      here,
      access,
      authorization,
    })
    if process.try_wait() is None {
      terminate(process.pid)
    }
    ended(process, "serve") |> ignore
  })
}

///|
/// Sends the process `pid` SIGTERM, as a container being stopped is.
async fn terminate(pid : Int32) -> Unit {
  @process.run("kill", ["-TERM", pid.to_string()], accepted_exit_code=_ => true)
  |> ignore
}

///|
/// How long a child that has been told to end may take, in milliseconds:
/// the drain `serve` is allowed and 10 s to end in.
const END : Int32 = @serve.DRAIN + 10000

///|
/// The exit code of `process`, a child told to end. One still running after
/// `END` is killed and fails the test, which says it was `name`.
async fn ended(process : @process.Process, name : String) -> Int32 {
  if @async.with_timeout_opt(END, () => process.wait()) is Some(code) {
    return code
  }
  @process.run("kill", ["-KILL", process.pid.to_string()], accepted_exit_code=_ => {
    true
  })
  |> ignore
  fail("\{name} did not end within \{END} ms of being told to")
}

///|
/// Whether the process `pid` is still running.
async fn running(pid : Int32) -> Bool {
  let probed = @process.run("kill", ["-0", pid.to_string()], stderr=Discard, accepted_exit_code=_ => {
    true
  })
  probed.exit_code == 0
}

///|
/// The code of `answer`'s first fault.
fn fault_code(answer : Json) -> String {
  guard answer is Object(fields) &&
    fields.get("faults") is Some(Array(faults)) &&
    faults.get(0) is Some(Object(fault)) &&
    fault.get("code") is Some(String(code)) else {
    return ""
  }
  code
}

///|
async test "all served commands authenticate and enforce roles on decoded requests" {
  with_served(setup=vitals, served => {
    let exe = binary()
    let viewer = credential(served.here[1], "viewer", "viewer")
    let replay = served.here[1] + ".observations"
    @fs.write_text(
      replay,
      (
        #|{"kind":"dockhand.observations","version":1,"start_ms":1,"end_ms":2,"hosts":[],"samples":[]}
      ),
    )
    let plan = replay + ".paths"
    @fs.write_text(plan, plan_input)
    let archive = replay + ".backup"
    @fs.write_text(archive, answered([..served.here, "backup"]).stringify())
    assert_false(test_manual.paths.is_empty())
    for path in test_manual.paths {
      let argv = path
        .split("/")
        .filter(w => w != "")
        .map(w => w.to_owned())
        .collect()
      let extra : Array[String] = match path {
        "/enroll" =>
          ["net-a/self", "--duties", "rex", "--reason", "setup", "--dry-run"]
        "/unenroll" => ["net-a/self", "--reason", "retire", "--dry-run"]
        "/environment" => ["ana"]
        "/inspect" => ["net-a/self"]
        "/mac/bootstrap" | "/mac/check" => ["desk"]
        "/mac/apply" => ["desk", "--dry-run"]
        "/network/throughput" => ["net-a/peer", "--key", "preview", "--dry-run"]
        "/network/diagnose" => ["desk"]
        "/network/replay" => [replay]
        "/network/plan" => [plan]
        "/network/history" => ["all", "--from-ms", "0", "--to-ms", "60000"]
        "/verify" => [archive]
        "/restore" => [archive, "--host", "net-a/self", "--dry-run"]
        "/preflight" => ["preview", "--dry-run"]
        "/mapping/inspect" => ["tailscale"]
        p if p.has_prefix("/mapping/") => ["tailscale", "--dry-run"]
        "/migrate/prepare" =>
          [
            "sample",
            "--batch",
            "move1",
            "--sha256",
            "a".repeat(64),
            "--dry-run",
          ]
        "/migrate/handoff" | "/migrate/compare" | "/migrate/verify" =>
          ["sample", "--batch", "move1"]
        p if p.has_prefix("/migrate/") =>
          ["sample", "--batch", "move1", "--dry-run"]
        "/dev/define" => ["base@2", "--pin", "jq@1.7", "--dry-run"]
        "/dev/source" =>
          [
            "jq@1.7", "--bytes", "5", "--sha256", "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
            "--dry-run",
          ]
        "/dev/apply" => ["sample", "--template", "base@1", "--dry-run"]
        "/dev/inspect" | "/user/inspect" => ["sample"]
        "/user/remove" => ["sample", "--keep-home", "--dry-run"]
        p if p.has_prefix("/user/") => ["sample", "--dry-run"]
        "/rex/ls" | "/rex/inspect" => []
        p if p.has_prefix("/rex/") => ["--dry-run"]
        "/relay-host/init" =>
          [
            "--provider", "manual", "--peer", "other", "--public", "11.0.0.1", "--dry-run",
          ]
        "/relay-host/retire" => ["--dry-run"]
        "/relay-host/firewall" =>
          ["41000", "--source", "11.0.0.3/32", "--dry-run"]
        "/relay-host/replace" => ["41000", "--evidence", replay]
        "/relay/inspect" => ["derp"]
        "/relay/deploy" =>
          [
            "41000", "--public", "11.0.0.1", "--to", "11.0.0.2:31000", "--dry-run",
          ]
        "/relay/report" => ["41000", "--to", "11.0.0.2:31000", "--dry-run"]
        "/relay/uninstall" => ["41000", "--dry-run"]
        "/relay/sync" => ["--dry-run"]
        "/service/recover" => ["1", "--dry-run"]
        "/service/check" => ["rex"]
        "/service/status" => []
        p if p.has_prefix("/service/") => ["--dry-run"]
        "/job/list" => []
        "/operator/issue" => ["--operator", "op1", "--role", "owner"]
        "/operator/revoke" => ["--operator", "op1", "--dry-run"]
        p if p.has_prefix("/job/") => ["42"]
        _ => []
      }
      let command = [..argv, ..extra]
      let remote = ["--server", served.url]
      let (missing, body, _) = run([..remote, ..command], exe~)
      assert_eq(
        (missing, fault_code(@json.parse(body))),
        (21, "no_credential"),
        msg=path,
      )
      let (code, out, _) = run([..served.here, ..command], exe~)
      assert_true(
        code == 0 ||
        code == 15 ||
        (
          path == "/mapping/import" &&
          code == 32 &&
          fault_code(@json.parse(out)) == "plan_changed"
        ) ||
        (
          path.has_prefix("/relay-host/") &&
          code == 18 &&
          field(@json.parse(out), "error") ==
          "Run dockhand relay-host init first."
        ) ||
        (path.has_prefix("/relay/") && (code == 18 || code == 28)) ||
        (code == 18 && path is ("/mac/check" | "/mac/profile" | "/mac/apply")) ||
        (
          code == 18 &&
          (
            path.has_prefix("/rex/") ||
            path.has_prefix("/migrate/") ||
            path.has_prefix("/user/") ||
            path.has_prefix("/dev/")
          ) &&
          fault_code(@json.parse(out)) == "job_failed"
        ) ||
        (
          code == 2 &&
          path
          is ("/service/recover"
          | "/service/start"
          | "/service/stop"
          | "/service/upgrade")
        ),
        msg=path,
      )
      let (status, answer, err) = run(
        [..remote, ..served.access, ..command],
        exe~,
      )
      assert_eq(err, "", msg=path)
      if path == "/backup" {
        assert_eq(status, code)
        for encoded in [answer, out] {
          assert_true(
            @json.parse(encoded)
            is { "kind": "dockhand.backup", "sealed": String(_), .. },
          )
        }
        assert_true(answer != out)
      } else if path is ("/report" | "/legacy") {
        assert_eq(status, code)
        assert_eq(
          report_without_clock(@json.parse(answer)),
          report_without_clock(@json.parse(out)),
        )
      } else if path == "/network/diagnose" {
        assert_eq(status, code)
        assert_eq(
          without_clock(@json.parse(answer)),
          without_clock(@json.parse(out)),
        )
      } else {
        assert_eq(
          (status, @json.parse(answer)),
          (code, @json.parse(out)),
          msg=path,
        )
      }
      if path.has_prefix("/relay-host/") ||
        path.has_prefix("/mac/") ||
        path.has_prefix("/mapping/") ||
        path.has_prefix("/rex/") ||
        path.has_prefix("/dev/") ||
        path.has_prefix("/migrate/") ||
        path.has_prefix("/user/") ||
        path
        is ("/legacy"
        | "/operator/issue"
        | "/network/throughput"
        | "/operator/revoke"
        | "/enroll"
        | "/unenroll"
        | "/environment"
        | "/backup"
        | "/verify"
        | "/restore"
        | "/db/export"
        | "/relay/ls"
        | "/relay/inspect"
        | "/relay/deploy"
        | "/relay/uninstall"
        | "/relay/sync"
        | "/service/install"
        | "/service/start"
        | "/service/stop"
        | "/service/recover"
        | "/service/upgrade"
        | "/service/uninstall"
        | "/preflight"
        | "/job/cancel"
        | "/job/resume") {
        let (code, out, _) = run(
          [..remote, "@credential", viewer, ..command],
          exe~,
        )
        assert_eq(
          (code, fault_code(@json.parse(out))),
          (28, "role_needed"),
          msg=path,
        )
      }
    }
    let (head, body) = @http.post_json(
      served.url + "/doctor",
      ToJson::to_json(@core.Request::Db(Export)),
      headers={ "Authorization": "Bearer \{viewer}" },
    )
    assert_eq((head.code, fault_code(body.json())), (403, "role_needed"))
    // A server that is not there is refused no_server.
    let (code, out, _) = run(["--server", "http://127.0.0.1:1", "doctor"])
    assert_eq((code, fault_code(@json.parse(out))), (10, "no_server"))
  })
}

///|
async test "every command in the manual has its path, served, with no list of its own" {
  // The commands, as `--help` lists them: one added to the manual is here
  // with no other edit, and so must its path be.
  let (_, index, _) = run(["--help"], tools=false)
  let named = index
    .split("\n")
    .filter_map(line => {
      let prefix = "- `\{@core.binary} "
      guard line.has_prefix(prefix) else { return None }
      let rest = line[prefix.length():]
      guard rest.find("`") is Some(end) else { return None }
      Some(rest[:end].to_owned())
    })
    .filter(name => {
      !name.contains(" ") &&
      name != "serve" &&
      name != "help" &&
      name != "here" &&
      name != "tools" &&
      name != "back" &&
      name != "proxy" &&
      name != "request"
    })
    .collect()
  let (code, api, _) = run(["help", "api"], tools=false)
  assert_eq(code, 0)
  let listed = []
  for line in api.split("\n") {
    if line.strip_prefix("- `POST ") is Some(rest) &&
      rest.find("`") is Some(end) {
      let path = rest[:end].to_owned()
      assert_eq(
        line.has_suffix(" A stream."),
        path == "/changes" || path.has_prefix("/job/"),
        msg=path,
      )
      listed.push(path)
    }
  }
  assert_eq(listed, test_manual.paths)
  for name in named {
    assert_true(
      listed.any(p => p == "/" + name || p.has_prefix("/\{name}/")),
      msg=name,
    )
  }
  with_served(served => {
    for
      path in ["/here", "/tools", "/back", "/proxy", "/job/run", "/service/run"] {
      assert_false(listed.contains(path))
      let (head, body) = @http.post_json(served.url + path, {
        "command": "proxy",
      })
      assert_eq(
        (head.code, fault_code(body.json())),
        (404, "unknown_path"),
        msg=path,
      )
    }
    for path in listed {
      let name = path.split("/").collect()[1].to_owned()
      let (_, body) = @http.post_json(served.url + path, {
        "command": Json::string(name),
      })
      assert_true(fault_code(body.json()) != "unknown_path", msg=path)
    }
  })
}

///|
async test "an unknown path is refused unknown_path, 404, its request id echoed and logged" {
  with_served(served => {
    let (head, body) = @http.post_json(
      served.url + "/nosuch",
      { "command": "nosuch" },
      headers={ "X-Request-Id": "test-1" },
    )
    assert_eq((head.code, fault_code(body.json())), (404, "unknown_path"))
    assert_eq(head.headers.get("X-Request-Id"), Some("test-1"))
    let (head, body) = @http.post_text(served.url + "/doctor", "{")
    assert_eq((head.code, fault_code(body.json())), (400, "bad_request"))
    let (head, body) = @http.get(served.url + "/healthz")
    assert_eq((head.code, body.json()), (200, { "live": true }))
    let logged = @fs.read_text(served.err)
    guard logged.split("\n").next() is Some(first) &&
      @json.parse(first) is Object(line) else {
      fail(logged)
    }
    assert_eq(line.get("request_id"), Some(Json::string("test-1")))
    assert_eq(line.get("path"), Some(Json::string("/nosuch")))
    assert_eq(line.get("status"), Some(Json::number(404)))
    for key in ["client", "method", "ms"] {
      assert_true(line.contains(key), msg=key)
    }
  })
}

///|
async test "serve refuses an address other than loopback: not_loopback, exit 8" {
  let (code, out, _) = run(["serve", "--listen", "0.0.0.0:0"])
  assert_eq((code, fault_code(@json.parse(out))), (8, "not_loopback"))
}

///|
/// What the server answers on `conn` once `text` is sent on it: the
/// response whole, up to the end of its chunked body.
async fn exchange(conn : @socket.Tcp, text : String) -> String {
  conn.write(@utf8.encode(text))
  let got = StringBuilder()
  while !got.to_string().has_suffix("0\r\n\r\n") {
    guard conn.read() is Some(bytes) else { break }
    got.write_string(@utf8.decode(bytes))
  }
  got.to_string()
}

///|
async test "sent SIGTERM, serve answers readyz not_ready and the request in flight, then ends" {
  with_served(served => {
    let address = @socket.Addr::parse(
      served.url.strip_prefix("http://").unwrap(),
    )
    let idle = @socket.Tcp::connect(address)
    defer idle.close()
    // A health check must leave the same connection usable for readiness.
    for path in ["/healthz", "/readyz"] {
      let response = exchange(idle, "GET \{path} HTTP/1.1\r\nHost: x\r\n\r\n")
      assert_true(response.has_prefix("HTTP/1.1 200"), msg=response)
    }
    // A request in flight: its body only half sent.
    let body = ToJson::to_json(@core.Request::Doctor).stringify()
    let flight = @socket.Tcp::connect(address)
    defer flight.close()
    flight.write(
      @utf8.encode(
        "POST /doctor HTTP/1.1\r\nHost: x\r\n\{served.authorization}Content-Length: \{body.length()}\r\n\r\n" +
        body[:5].to_owned(),
      ),
    )
    @async.sleep(100)
    terminate(served.pid)
    // It takes no new connection.
    let mut refused = false
    for i = 0; i < 200 && !refused; i = i + 1 {
      refused = try {
        @socket.Tcp::connect(address).close()
        false
      } catch {
        _ => true
      }
      @async.sleep(10)
    }
    assert_true(refused, msg="it still takes new connections")
    let ready = exchange(idle, "GET /readyz HTTP/1.1\r\nHost: x\r\n\r\n")
    assert_true(ready.has_prefix("HTTP/1.1 503"), msg=ready)
    assert_true(ready.contains("\"code\":\"not_ready\""), msg=ready)
    let answered = exchange(flight, body[5:].to_owned())
    assert_true(answered.has_prefix("HTTP/1.1 200"), msg=answered)
    assert_true(answered.contains("\"findings\":[]"), msg=answered)
    // Then it ends, with nothing more sent to it.
    for i = 0; i < 500 && running(served.pid); i = i + 1 {
      @async.sleep(10)
    }
    assert_true(!running(served.pid), msg="it did not end")
  })
}

///|
async test "sent SIGTERM, serve ends though its clients keep their connections open" {
  with_served(served => {
    let address = @socket.Addr::parse(
      served.url.strip_prefix("http://").unwrap(),
    )
    // One has been answered, the other has sent nothing.
    let answered = @socket.Tcp::connect(address)
    defer answered.close()
    let response = exchange(
      answered, "GET /healthz HTTP/1.1\r\nHost: x\r\n\r\n",
    )
    assert_true(response.has_prefix("HTTP/1.1 200"), msg=response)
    let silent = @socket.Tcp::connect(address)
    defer silent.close()
    @async.sleep(100)
    terminate(served.pid)
    for i = 0; i < 500 && running(served.pid); i = i + 1 {
      @async.sleep(10)
    }
    assert_true(!running(served.pid), msg="it did not end")
  })
}

///|
async test "through --server changes --follow prints each change as it commits, and the server's stream ends once its client left" {
  with_served(served => {
    let db = served.here[1]
    follows(db, ["--server", served.url, ..served.access])
    // Its next event finds the client gone: the request ends, logged.
    let ended = () => @fs.read_text(served.err).contains("\"/changes\"")
    for i = 0; i < 200 && !ended(); i = i + 1 {
      changed(db, "d\{i}")
      @async.sleep(20)
    }
    assert_true(ended())
  })
}

///|
async test "through --server a job is queued, run by the runner the server spawns, and waited for" {
  with_served(served => {
    let via = ["--server", served.url, ..served.access]
    assert_eq(
      answered(
        [
          ..reviewed_command([..via, "preflight", "check"]),
          "--wait",
          "--timeout",
          "10",
        ],
      ),
      { "findings": [] },
    )
  })
}

///|
/// What the binary answers `args`: its exit code and its JSON.
async fn ran(args : Array[String]) -> (Int32, Json) {
  let (code, out, _) = run(args)
  (code, @json.parse(out))
}

///|
/// The field `key` of `answer`, a string, or empty.
fn field(answer : Json, key : String) -> String {
  guard answer is Object(fields) && fields.get(key) is Some(String(text)) else {
    return ""
  }
  text
}

///|
/// Every row of the audit of the store at `db`: who, the command and verb,
/// and the outcome.
async fn audit_of(db : String) -> Array[(String, String, String)] {
  let store = @db.open(
    db,
    migrations=@core.migrations,
    tables=@operators.tables,
  )
  defer store.close()
  @operators.audited(store).map(row => {
    let request = @json.parse(row.request) catch { _ => Json::null() }
    let named = "\{field(request, "command")} \{field(request, "verb")}"
    (row.who, named.trim().to_owned(), row.outcome)
  })
}

///|
async test "a caller below a command's role is refused role_needed, 403, and the audit keeps the call; one with no credential, no_credential" {
  with_served(served => {
    let db = served.here[1]
    let viewer = [
      "--server",
      served.url,
      "@credential",
      credential(db, "vi", "viewer"),
    ]
    assert_eq(ran([..viewer, "doctor"]), (0, { "findings": [] }))
    let issue = ["operator", "issue", "--operator", "x", "--role", "viewer"]
    let (code, answer) = ran([..viewer, ..issue])
    assert_eq((code, fault_code(answer)), (28, "role_needed"))
    let (code, answer) = ran(["--server", served.url, ..issue])
    assert_eq((code, fault_code(answer)), (21, "no_credential"))
    let (head, body) = @http.post_json(
      served.url + "/operator/issue",
      {
        "kind": "dockhand.request",
        "version": 1,
        "command": "operator",
        "verb": "issue",
        "operator": "x",
        "role": "viewer",
      },
      headers={ "Authorization": "Bearer \{viewer[3]}" },
    )
    assert_eq((head.code, fault_code(body.json())), (403, "role_needed"))
    // A credential revoked or never issued is bad_credential, 401.
    let (code, answer) = ran([
      "--server",
      served.url,
      "@credential",
      "op_x",
      "doctor",
    ])
    assert_eq((code, fault_code(answer)), (23, "bad_credential"))
    // Every call of a write is a row, refused or answered; a read is none.
    let rows = audit_of(db)
    assert_eq(rows, [
      ("vi", "operator issue", "role_needed"),
      ("anyone", "operator issue", "no_credential"),
      ("vi", "operator issue", "role_needed"),
    ])
    let (code, _) = ran([..served.access, "--server", served.url, ..issue])
    assert_eq(code, 0)
    assert_eq(audit_of(db).last(), Some(("op1", "operator issue", "answered")))
  })
}

///|
async test "an irreversible command without --confirm answers its plan and changes nothing; a plan unknown, another's, used or changed is refused and nothing runs; its plan runs it once" {
  with_served(served => {
    let db = served.here[1]
    let admin = ["--server", served.url, ..served.access]
    let ana = [
      "--server",
      served.url,
      "@credential",
      credential(db, "ana", "viewer"),
    ]
    let revoke = ["operator", "revoke", "--operator", "ana"]
    let (code, plan) = ran([..admin, ..revoke])
    assert_eq(code, 0, msg=plan.stringify())
    assert_true(
      plan.stringify().has_suffix("\"changed\":false}"),
      msg=plan.stringify(),
    )
    let id = field(plan, "plan_id")
    assert_true(field(plan, "plan").has_prefix("ends 1 credential of `ana`"))
    assert_eq(
      field(plan, "confirm"),
      "\{@core.binary} operator revoke --operator ana --confirm \{id}",
    )
    // Nothing changed: ana's credential still serves.
    assert_eq(ran([..ana, "doctor"]).0, 0)
    let (code, answer) = ran([..admin, ..revoke, "--confirm", "nosuch"])
    assert_eq((code, fault_code(answer)), (29, "no_plan"))
    // Another operator, the local one, may not confirm op1's plan.
    let (code, answer) = ran([..revoke, "--confirm", id, ..served.here])
    assert_eq((code, fault_code(answer)), (29, "no_plan"))
    assert_eq(ran([..ana, "doctor"]).0, 0)
    // Its plan runs it, once.
    let (code, answer) = ran([..admin, ..revoke, "--confirm", id])
    assert_eq(code, 0, msg=answer.stringify())
    assert_true(
      answer
      .stringify()
      .has_prefix(
        "{\"changed\":true,\"credentials\":1,\"undo\":null,\"irreversible\":",
      ),
      msg=answer.stringify(),
    )
    let (code, answer) = ran([..ana, "doctor"])
    assert_eq((code, fault_code(answer)), (23, "bad_credential"))
    let (code, answer) = ran([..admin, ..revoke, "--confirm", id])
    assert_eq((code, fault_code(answer)), (30, "plan_used"))
    // The world moved after its plan: refused, and nothing ends.
    let bo = [
      "--server",
      served.url,
      "@credential",
      credential(db, "bo", "viewer"),
    ]
    let revoke = ["operator", "revoke", "--operator", "bo"]
    let id = field(ran([..admin, ..revoke]).1, "plan_id")
    credential(db, "bo", "viewer") |> ignore
    let (code, answer) = ran([..admin, ..revoke, "--confirm", id])
    assert_eq((code, fault_code(answer)), (32, "plan_changed"))
    assert_eq(ran([..bo, "doctor"]).0, 0)
    // Each call was a row of the audit.
    let outcomes = audit_of(db)
      .filter(row => row.1 == "operator revoke")
      .map(row => row.2)
    assert_eq(outcomes, [
      "answered", "no_plan", "no_plan", "answered", "plan_used", "answered", "plan_changed",
    ])
  })
}

///|
async test "operator issue shows its token once and list never; a contact is masked unless an admin reveals it, and the reveal is audited" {
  with_served(served => {
    let db = served.here[1]
    let admin = ["--server", served.url, ..served.access]
    let issue = [
      "operator", "issue", "--operator", "cy", "--role", "editor", "--contact", "cy@example.com",
    ]
    let (code, dry) = ran([..issue, "--dry-run", ..served.here])
    assert_eq(code, 0, msg=dry.stringify())
    assert_true(dry.stringify().contains("\"token\":null"), msg=dry.stringify())
    let (code, issued) = ran([..issue, ..served.here])
    assert_eq(code, 0, msg=issued.stringify())
    let token = field(issued, "token")
    assert_true(token.has_prefix("op_"), msg=issued.stringify())
    let (_, listed) = ran([..admin, "operator", "list"])
    let text = listed.stringify()
    assert_true(
      !text.contains(token) && !text.contains("cy@example.com"),
      msg=text,
    )
    assert_true(text.contains("\"contact\":\"c***\""), msg=text)
    // The dry run issued none: op1's and cy's.
    guard listed is Object(fields) &&
      fields.get("credentials") is Some(Array(all)) else {
      fail(text)
    }
    assert_eq(all.length(), 2)
    let (code, revealed) = ran([..admin, "operator", "list", "--reveal"])
    assert_eq(code, 0)
    assert_true(revealed.stringify().contains("\"cy@example.com\""))
    let editor = ["--server", served.url, "@credential", token]
    let (code, answer) = ran([..editor, "operator", "list", "--reveal"])
    assert_eq((code, fault_code(answer)), (28, "role_needed"))
    assert_eq(ran([..editor, "operator", "list"]).0, 0)
    let reveals = audit_of(db).filter(row => row.1 == "operator list")
    assert_eq(reveals, [
      ("op1", "operator list", "answered"),
      ("cy", "operator list", "role_needed"),
    ])
    guard issued is Object(fields) &&
      fields.get("undo") is Some(Array([String(line)])) else {
      fail("missing undo")
    }
    assert_false(line.contains(token))
    let revoke = line.split(" ").drop(1).map(word => word.to_owned()).collect()
    let plan = answered([..served.here, ..revoke])
    let confirm = field(plan, "confirm")
      .split(" ")
      .drop(1)
      .map(word => word.to_owned())
      .collect()
    let result = answered([..served.here, ..confirm])
    assert_true(field(result, "irreversible") != "")
    assert_eq(ran([..editor, "doctor"]).0, 23)
    assert_false(
      answered([..admin, "operator", "list"])
      .stringify()
      .contains(field(issued, "credential")),
    )
  })
}

///|
async test "interruption between enqueue and commit rolls back intent and cursor" {
  with_store(db => {
    let store = jobs_store(db)
    store.write(dry_run=false, tx => {
      tx.execute(
        "CREATE TRIGGER interrupt BEFORE INSERT ON changes BEGIN SELECT RAISE(ABORT, 'interrupted'); END",
        [],
      )
    })
    |> ignore
    store.close()
    let (code, result) = ran(
      reviewed_command(["preflight", "first", "--db", db]),
    )
    assert_eq((code, fault_code(result)), (3, "bad_store"))
    let snapshot = answered(["db", "export", "--db", db])
    guard snapshot is Object(fields) &&
      fields.get("tables") is Some(Object(tables)) else {
      fail("no tables")
    }
    for table in ["preflight", "jobs", "changes"] {
      assert_eq(tables.get(table), Some([]))
    }
    assert_eq(field(snapshot, "cursor"), "0")
  })
}

///|
async test "concurrent first opens create one store and issue one credential" {
  let root = @tempdir.make("dockhand-first-")
  defer @fs.remove(root, recursive=true)
  let db = "\{root}/.local/share/dockhand/dockhand.db"
  let exe = binary()
  let args = ["operator", "issue", "--operator", "ops", "--role", "viewer"]
  let mut issued = 0
  @async.with_task_group(group => {
    for _ in 0..<6 {
      group.spawn_bg(() => {
        let result = @process.run(
          exe,
          args,
          inherit_env=false,
          extra_env={ "HOME": root },
          stdout=Collect,
          stderr=Collect,
          accepted_exit_code=_ => true,
        )
        if result.exit_code != 0 {
          fail(result.stdout_text() + result.stderr_text())
        }
        let answer = @json.parse(result.stdout_text())
        if field(answer, "token") != "" {
          issued += 1
        } else {
          assert_true(result.stdout_text().contains("\"changed\":false"))
        }
      })
    }
  })
  assert_eq(issued, 1)
  let here = ["--db", db]
  let first = answered([..here, "db", "export"])
  assert_eq(first, answered([..here, "db", "export"]))
  assert_eq(field(first, "cursor"), "1")
  assert_false(first.stringify().contains("op_"))
  guard first is Object(fields) else { fail("no store") }
  assert_eq(fields.get("version"), Some(14))
  let (code, answer) = ran(
    [..here, "operator", "issue", "--operator", "ops", "--role", "owner"],
  )
  assert_eq((code, fault_code(answer)), (36, "credential_exists"))
  let dry = answered(
    [..here, "operator", "revoke", "--operator", "ops", "--dry-run"],
  )
  assert_true(dry.stringify().contains("\"credentials\":1"))
  assert_eq(field(answered([..here, "db", "export"]), "cursor"), "1")
  let second = answered(["--db", "\{root}/other/store.db", "db", "export"])
  assert_eq(field(second, "cursor"), "0")
}

///|
async test "versioned files stdin and HTTP reject malformed or unknown inputs before writes" {
  with_served(served => {
    let path = served.here[1] + ".request"
    let exe = binary()
    let valid = "{\"kind\":\"dockhand.request\",\"version\":1,\"command\":\"doctor\"}"
    @fs.write_text(path, valid)
    assert_eq(answered(["request", path]), { "findings": [] })
    let (code, err) = streamed(
      ["--server", served.url, ..served.access, "request", "-"],
      (feed, out) => {
        feed.write(@utf8.encode(valid))
        feed.close()
        assert_eq(@json.parse(next_line(out)), { "findings": [] })
        out.close()
      },
    )
    assert_eq((code, err), (0, ""))
    for
      (text, exit_code, reason) in [
        ("{", 14, "bad_input"),
        ("{}", 33, "unknown_kind"),
        (
          "{\"kind\":\"dockhand.request\",\"version\":2,\"command\":\"doctor\"}",
          34, "unknown_version",
        ),
        (
          "{\"kind\":\"dockhand.request\",\"version\":1,\"command\":\"doctor\",\"extra\":0}",
          35, "unknown_field",
        ),
        (
          "{\"kind\":\"dockhand.request\",\"version\":1,\"command\":\"preflight\",\"key\":\"x\",\"dry_run\":\"true\"}",
          14, "bad_input",
        ),
        (
          "{\"kind\":\"dockhand.request\",\"version\":1,\"command\":\"doctor\",\"command\":\"doctor\"}",
          14, "bad_input",
        ),
        (" ".repeat(65537), 12, "too_large"),
      ] {
      @fs.write_text(path, text)
      let (code, out, _) = run(["request", path], exe~)
      assert_eq((code, fault_code(@json.parse(out))), (exit_code, reason))
      assert_true(out.contains("\"fix\":\"") && !out.contains("\"fix\":\"\""))
    }
    let (head, body) = @http.post_json(
      served.url + "/doctor",
      {
        "kind": "dockhand.request",
        "version": 2,
        "command": "preflight",
        "key": "x",
      },
      headers={ "Authorization": "Bearer \{served.access[1]}" },
    )
    assert_eq((head.code, fault_code(body.json())), (400, "unknown_version"))
    assert_eq(answered([..served.here, "job", "list"]), { "jobs": [] })
    let help = run(["help", "all"], exe~, tools=false).1
    for
      placeholder in [
        "Say here", "{const:", "{table:", "to replace", "dockhand tick", "dockhand count",
        "--token",
      ] {
      assert_false(help.contains(placeholder))
    }
  })
}

///|
async test "clients refuse external endpoints before optokens and authenticate loopback" {
  with_served(served => {
    let root = @tempdir.make("dockhand-profile-")
    defer @fs.remove(root, recursive=true)
    let (_, env) = fixture(root, [])
    env["TEST_FIELD"] = served.access[1]
    @fs.write_text(
      "\{root}/optokens",
      (
        #|#!/bin/sh
        #|echo "$*" >> "$HOME/calls"
        #|[ "$*" = "get dockhand --field DOCKHAND_OPERATOR_TOKEN" ] || exit 1
        #|printf %s "$TEST_FIELD"
      ),
    )
    @fs.chmod("\{root}/optokens", 0o700)
    let exe = binary()
    for command in ["doctor", "changes"] {
      let result = @process.run(
        exe,
        ["--server", "http://192.0.2.1:80", command],
        inherit_env=false,
        extra_env=env,
        stdin=Empty,
        stdout=Collect,
        accepted_exit_code=_ => true,
      )
      assert_eq(
        (result.exit_code, fault_code(@json.parse(result.stdout_text()))),
        (8, "not_loopback"),
      )
    }
    assert_false(@fs.exists("\{root}/calls"))
    let result = @process.run(
      exe,
      ["--server", served.url, "doctor"],
      inherit_env=false,
      extra_env=env,
      stdout=Collect,
      stderr=Collect,
    )
    assert_eq(@json.parse(result.stdout_text()), { "findings": [] })
    assert_eq(result.stderr_text(), "")
    assert_eq(
      @fs.read_text("\{root}/calls"),
      "get dockhand --field DOCKHAND_OPERATOR_TOKEN\n",
    )
    assert_false(@fs.read_text(served.err).contains(served.access[1]))
  })
}

///|
async test "a killed runner resumes after its last checkpoint" {
  with_store(db => {
    let root = @tempdir.make("dockhand-runner-")
    defer @fs.remove(root, recursive=true)
    let (_, env) = fixture(root, [])
    let exe = binary()
    let store = jobs_store(db)
    defer store.close()
    let id = @jobs.queue(
      store,
      ToJson::to_json(
        @core.Request::Preflight(key="resume", confirm=None, dry_run=false),
      ),
    )
    let here = ["--db", db, "job"]
    assert_eq(run([..here, "wait", id, "--timeout", "0"]).0, 19)
    let dry = answered([..here, "cancel", id, "--dry-run"])
    assert_eq(field(dry, "status"), "canceled")
    assert_eq(status(db, id), "queued")
    @fs.write_text(
      "\{root}/rex",
      "#!/bin/sh\n: > '\{root}/started'\nexec /bin/sleep 2\n",
    )
    @async.with_task_group(group => {
      let runner = @process.spawn(
        group,
        exe,
        [..here, "run", id],
        inherit_env=false,
        extra_env=env,
        accepted_exit_code=_ => true,
      )
      @async.with_timeout(5000, () => {
        while !@fs.exists("\{root}/started") {
          @async.sleep(10)
        }
      })
      @process.run("kill", ["-KILL", runner.pid.to_string()]) |> ignore
      ended(runner, "the killed runner") |> ignore
    })
    store.write(dry_run=false, tx => {
      tx.execute("UPDATE jobs SET lease_until=0 WHERE id=?", [Text(id)])
    })
    |> ignore
    assert_eq(status(db, id), "lost")
    assert_eq(@jobs.events(store, id, 0L).0.length(), 1)
    assert_eq(
      field(answered([..here, "resume", id, "--dry-run"]), "status"),
      "queued",
    )
    assert_eq(status(db, id), "lost")
    fixture(root, []) |> ignore
    @process.run(
      exe,
      reviewed_command([..here, "resume", id]),
      inherit_env=false,
      extra_env=env,
      stdout=Discard,
    )
    |> ignore
    assert_eq(answered([..here, "wait", id, "--timeout", "10"]), {
      "findings": [],
    })
    assert_eq(@jobs.events(store, id, 0L).0.length(), 3)
  })
}

///|
async test "cancel a queued check once and refuse its wait" {
  with_store(db => {
    let store = jobs_store(db)
    let id = @jobs.queue(
      store,
      ToJson::to_json(
        @core.Request::Preflight(key="cancel", confirm=None, dry_run=false),
      ),
    )
    store.close()
    let cmd = ["job", "cancel", id, "--db", db]
    let preview = answered([..cmd, "--dry-run"])
    assert_true(field(preview, "irreversible") != "")
    let planned = reviewed_command(cmd)
    let stale = reviewed_command(cmd)
    assert_eq(status(db, id), "queued")
    assert_eq(ran([..planned, "--dry-run"]).0, 2)
    assert_eq(answered(planned), preview)
    assert_eq(ran(planned).0, 30)
    assert_eq(ran(stale).0, 32)
    let retry = answered(cmd)
    assert_true(retry.stringify().contains("\"changed\":false"))
    assert_eq(run(["job", "wait", id, "--db", db]).0, 17)
  })
}

///|
async test "discovery grants no management and keeps equal names distinct" {
  with_served(server => {
    let via = ["--server", server.url, ..server.access]
    let listing = answered([..via, "ls"])
    guard listing is { "scope": "visible", "nodes": Array(rows), .. } else {
      fail(listing.stringify())
    }
    assert_eq(rows.length(), 2)
    assert_true(
      rows[0] is { "host": "net-a/self", "self": True, "managed": False, .. },
    )
    assert_true(
      rows[1] is { "host": "net-a/peer", "self": False, "managed": Null, .. },
    )
    let single = answered([..server.here, "inspect", "net-a/peer"])
    guard single is { "nodes": Array(nodes), .. } else { fail("no nodes") }
    assert_eq(nodes, [rows[1]])
    assert_eq(ran([..via, "inspect", "desk"]).0, 2)
    assert_eq(answered([..via, "ls"]), listing)
  })
}
