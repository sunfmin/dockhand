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
  let (message, fix) = setup_refusal(
    "echo noise >&2; printf '{\"steps\":[{\"step\":\"power\"}'; exec /bin/sleep 20",
    repairs=["power", "boot"],
    timeout_ms=1000,
  )
  assert_eq(
    message, "Mac setup, repairing power, boot, ran past its limit of 1000 ms and was stopped. Last words: {\"steps\":[{\"step\":\"power\"}",
  )
  assert_true(fix.contains("load") && fix.contains("dockhand mac check desk"))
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
  let long = "x".repeat(200) + "end"
  for said in ["{\"steps\":", "[]", "{\"steps\":1}", long] {
    let (message, fix) = setup_refusal("printf '%s' '\{said}'")
    assert_true(
      message.has_prefix(
        "Mac setup, checking, answered what could not be read. Last words: ",
      ) &&
      message.has_suffix(if said == long { "xend" } else { said }) &&
      message.length() < 300,
      msg=message,
    )
    assert_true(fix.contains("dockhand mac bootstrap desk"))
  }
}
