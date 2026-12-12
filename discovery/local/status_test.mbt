///|
/// PATH is process-wide and async tests run concurrently. Exercise the
/// observer in one sequence and restore the environment on every exit.
async test "collect runs tailscale status --json and handles failed observations" {
  if @env.get_env_var("DOCKHAND_LIVE_TAILSCALE") == Some("1") {
    let live = @local.collect(source="system", timeout_ms=10000)
    assert_true(live.observation.scope is Visible(_))
    assert_true(live.sightings.length() > 1)
    assert_true(live.sightings[0].is_self)
    for row in live.sightings {
      assert_true(!row.key.id.is_empty())
      assert_true(row.presence != Unknown)
    }
    println("Authorized Tailscale view parsed")
  }
  let tmp = @fs.tmpdir(prefix="discovery")
  defer @fs.remove(tmp, recursive=true)
  let calls = "\{tmp}/calls"
  let path = @env.get_env_var("PATH").unwrap()
  defer @env.set_env_var("PATH", path)
  let saved = @env.get_env_var("TRUEFIT_FAULT")
  defer (match saved {
    Some(value) => @env.set_env_var("TRUEFIT_FAULT", value)
    None => @env.unset_env_var("TRUEFIT_FAULT")
  })
  let cwd = @env.current_dir().unwrap()
  @env.set_env_var("PATH", "\{cwd}/tests/fake")
  @env.set_env_var("DOCKHAND_TEST_CALLS", calls)
  defer @env.unset_env_var("DOCKHAND_TEST_CALLS")
  @env.unset_env_var("TRUEFIT_FAULT")
  let start = @env.now().reinterpret_as_int64()
  let v = @local.collect(source="system", timeout_ms=3000)
  assert_true(v.observation.scope == Visible("net-a"))
  assert_eq(v.observation.source, "system")
  assert_true(
    @discovery.in_window(
      v.observation.at_ms,
      since_ms=start,
      now_ms=@env.now().reinterpret_as_int64(),
    ),
  )
  assert_eq(v.sightings.length(), 2)
  assert_eq(v.sightings[1].addresses, ["100.64.0.2", "fd00::2"])
  for
    (fault, expected) in [
      ("denied", @discovery.Denied),
      ("logged-out", LoggedOut),
      ("unavailable", Unavailable),
    ] {
    @env.set_env_var("TRUEFIT_FAULT", fault)
    let failed = @local.collect(source="system", timeout_ms=3000)
    assert_true(failed.observation.scope == expected)
    assert_eq(failed.sightings.length(), 0)
  }
  assert_eq(@fs.read_lines(calls), Array::make(4, "status --json"))
  @env.set_env_var("PATH", tmp)
  let absent = @local.collect(source="system", timeout_ms=3000)
  assert_true(absent.observation.scope == Unavailable)
  // Cancel during a failed launch. Before submission cancellation alone
  // wins, and after completion the caller gets Unavailable. Vary the
  // number of yields to exercise the overlap without a wall-clock delay.
  for turns in 1..<=128 {
    @async.with_task_group(group => {
      let task = group.spawn(() => {
        @local.collect(source="system", timeout_ms=3000)
      })
      for _ in 0..<turns {
        @async.pause()
      }
      task.cancel()
    }) catch {
      @os_error.OsError(NotFound, ..) => break
      err => raise err
    }
  } nobreak {
    fail("cancellation never propagated the missing executable error")
  }
  let exe = "\{tmp}/tailscale"
  @fs.write_text(exe, "#!/bin/sh\nexec /bin/sleep 5\n", permission=0o600)
  let blocked = @local.collect(source="system", timeout_ms=3000)
  assert_eq(blocked.observation.scope, Denied)
  @fs.chmod(exe, 0o700)
  let timeout = @local.collect(source="system", timeout_ms=30)
  assert_eq(timeout.observation.scope, Unavailable)
}
