///|
async test "a slow read outlasts a quick probe's bound, any other program is stopped at it" {
  let slow = (PROBE_MS + 500).to_double() / 1000.0
  let args = ["-c", "/bin/sleep \{slow}; printf whole"]
  @async.with_task_group(group => {
    group.spawn_bg(() => {
      assert_eq(inspect_local("/bin/sh", args), Err("timeout"))
    })
    // A starved host may take the slow read past its own bound: it is asked
    // again. Under the quick bound no try could end.
    for tries = 1; ; tries = tries + 1 {
      let read = inspect_local("/bin/bash", args)
      if read is Err("timeout") && tries < 3 {
        continue
      }
      assert_eq(read, Ok("whole"))
      break
    }
  })
}

///|
async test "a stopped Rex server is absent only to a caller that asks" {
  let args = ["-c", "echo 'Error: Rex server is not running' >&2; exit 1"]
  assert_eq(inspect_local("/bin/sh", args), Err("unavailable"))
  assert_eq(
    inspect_local("/bin/sh", args, distinguish_absence=true),
    Err("absent"),
  )
}
