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
      [
        "mac",
        "settings",
        "diagnose",
        "/nonexistent/boltdisplay",
        "0".repeat(64),
      ],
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

///|
async test "the registered screen and exact sender commands reject operator and shell arguments" {
  for
    (name, terms) in [
      (
        "here",
        [
          "screen-id", "--login-once --hold", "--resume", "optokens status", "disconnected",
          "unknown", "--login-once --unlock-once --hold", "focus",
        ],
      ),
      (
        "mac",
        [
          "settings diagnose", "DARWIN_USER_TEMP_DIR", "sessionProtocol", "tailscaled",
        ],
      ),
    ] {
    let (code, out, _) = run([name, "--help"], tools=false)
    assert_eq(code, 0)
    for term in terms {
      assert_true(out.contains(term), msg=term)
    }
  }
  for
    args in [
      [
        "here", "screen", "mini.example.invalid", "--direct", "--login-once", "--hold",
        "901",
      ],
      [
        "here", "screen", "mini.example.invalid", "--direct", "--login-once", "--unlock-once",
        "--hold", "901",
      ],
      ["mac", "settings", "diagnose", "/bin/sh", "0".repeat(64)],
      [
        "mac",
        "settings",
        "diagnose",
        "/tmp/boltdisplay",
        "0".repeat(64),
        "--command",
        "anything",
      ],
    ] {
    for prefix in [[], ["--server", "http://127.0.0.1:1"], ["--db", "unused"]] {
      let (code, out, _) = run([..prefix, ..args], tools=false)
      assert_eq(
        code,
        if prefix.is_empty() && args[0] == "here" {
          1
        } else {
          2
        },
        msg=out,
      )
    }
  }
}
