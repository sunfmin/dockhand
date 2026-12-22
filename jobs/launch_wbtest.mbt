///|
async test "a failed launch during cancellation propagates the original process error" {
  let missing = "no-such-perl-tide-cli"
  let why = try {
    launch(missing, [])
    fail("unexpectedly launched \{missing}")
  } catch {
    Unspawned(why~, ..) => why
    error => raise error
  }
  // Cancel at successive yields. Before submission only cancellation arrives,
  // and after the failed launch the caller has already received Unspawned.
  for turns in 1..<=128 {
    @async.with_task_group(group => {
      let task = group.spawn(() => launch(missing, []))
      for _ in 0..<turns {
        @async.pause()
      }
      task.cancel()
    }) catch {
      Unspawned(..) => continue
      error => {
        assert_eq(error.to_string(), why)
        return
      }
    }
  }
  fail("cancellation never propagated the missing program error")
}
