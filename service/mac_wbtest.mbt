///|
/// What an operator is told when the setup script is `script`.
async fn setup_refusal(
  script : String,
  repairs~ : Array[String] = [],
  timeout_ms~ : Int32 = SETUP_MS,
) -> (String, String) {
  guard setup_pass("desk", repairs, script~, timeout_ms~)
    is Err(Refused(faults=[{ code: JobFailed, message, fix, }], ..)) else {
    fail("the pass was not refused")
  }
  (message, fix)
}

///|
async test "a Mac setup past its limit says which pass, how long and how far it came" {
  // Its words wait on bash to start: a starved host is given longer.
  for limit = 300; ; limit = limit * 4 {
    let (message, fix) = setup_refusal(
      "printf '{\"steps\":[{\"step\":\"power\"}'; echo noise >&2; exec /bin/sleep 60",
      repairs=["power", "boot"],
      timeout_ms=limit,
    )
    if message.has_suffix("Last words: none") && limit < 10000 {
      continue
    }
    assert_eq(
      message,
      "Mac setup, repairing power, boot, ran past its limit of \{limit} ms and was stopped. Last words: {\"steps\":[{\"step\":\"power\"}",
    )
    assert_true(fix.contains("load") && fix.contains("dockhand mac check desk"))
    break
  }
}

///|
async test "a Mac setup that fails says its exit code and last words" {
  let (message, fix) = setup_refusal(
    "echo early >&2; printf 'fork:\\tno more\\n\\n' >&2; echo '{}'; exit 7",
  )
  assert_eq(
    message, "Mac setup, checking, exited with code 7. Last words: fork: no more",
  )
  assert_true(fix.contains("last words") && !fix.contains("load"))
  // With nothing on stderr they are the script's own answer.
  let (message, _) = setup_refusal(
    "echo '{\"error\":\"Run on macOS\"}'; exit 2",
  )
  assert_eq(
    message, "Mac setup, checking, exited with code 2. Last words: {\"error\":\"Run on macOS\"}",
  )
  let (message, _) = setup_refusal("kill -9 $$")
  assert_eq(
    message, "Mac setup, checking, was ended by signal 9. Last words: none",
  )
}

///|
async test "a Mac setup whose answer cannot be read shows the end of it" {
  // Up to 200 characters are shown whole, and of more the last 200.
  let whole = ["{\"steps\":", "[]", "{\"steps\":1}", "y".repeat(150)]
  let cases = [
    ..whole.map(said => (said, said)),
    ("x".repeat(200) + "end", "x".repeat(197) + "end"),
  ]
  for pair in cases {
    let (said, shown) = pair
    let (message, fix) = setup_refusal("printf '%s' '\{said}'")
    assert_eq(
      message,
      "Mac setup, checking, answered what could not be read. Last words: \{shown}",
    )
    assert_true(fix.contains("dockhand mac bootstrap desk"))
  }
}
