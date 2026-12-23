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

///|
async test "screen sharing is documented and stays outside the operator API" {
  let (code, help, _) = run(["here", "--help"], tools=false)
  assert_eq(code, 0)
  for
    term in [
      "here screen", "--direct", "--tailhopper", "--socks-port", "--probe", "--url-only",
      "FileVault", "noVNC", "iPhone", "--client FULL_ID --block FULL_BLOCK_ID", "--check-viewer",
      "lock again",
    ] {
    assert_true(help.contains(term), msg=term)
  }
  let screen = ["here", "screen", "mini.example.invalid", "--direct", "--local"]
  for
    args in [
      screen,
      ["--server", "http://127.0.0.1:1", ..screen],
      [..screen, "--server", "http://127.0.0.1:1"],
    ] {
    let (exit, out, _) = run(args, tools=false)
    assert_eq(exit, if args[0] == "--server" { 2 } else { 1 }, msg=out)
    assert_false(out.contains("vnc://"))
  }
}
