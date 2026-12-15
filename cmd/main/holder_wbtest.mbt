///|
async test "account holder can locate the session without a server or store" {
  let (code, out, _) = run(["here", "status"], tools=false)
  assert_eq(code, 0, msg=out)
  assert_true(
    @json.parse(out) is { "desktop": False, "location": "unknown", .. },
  )
}
