///|
async test "account holder can locate the session without a server or store" {
  let (code, out, _) = run(["here", "status"], tools=false)
  assert_eq(code, 0, msg=out)
  assert_true(
    @json.parse(out) is { "desktop": False, "location": String(_), .. },
  )
}

///|
async test "personal commands refuse a substituted home and explain the next step" {
  for
    args in [
      ["here", "copy", "--local"],
      [
        "tools", "install", "formula", "jq@1.7.1", "--manager-downloads", "--apply",
      ],
      ["back", "enable", "test@invalid", "30096", "2222", "--authorize"],
    ] {
    let (code, out, err) = run(args, tools=false)
    assert_eq(code, 1, msg=out)
    assert_eq(err, "")
    assert_true(
      @json.parse(out)
      is { "error": "holder_unavailable", "fix": String(_), .. },
    )
  }
}
