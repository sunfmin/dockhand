///|
async test "settings uses only the holder login and a fixed page on this Mac" {
  let open = ["mac", "settings", "open"]
  service_fixture("Linux", (exe, root, env) => {
    let args = [..open, "sharing"]
    assert_true(
      invoke(exe, env, args)
      is { "mac": "settings", "status": "unsupported", .. },
    )
    managers(root, "Darwin")
    assert_true(
      invoke(exe, env, args)
      is { "status": "unavailable", "fix": String(_), .. },
    )
    for
      bad in [
        ["--server", "invalid", ..args],
        [..args, "--server", "invalid"],
        ["--db", root + "/db", ..args],
        [..args, "--db", root + "/db"],
        [..open, "x-apple.systempreferences:bad"],
        [..open, "run", "/bin/sh"],
        ["mac", "settings", "click", "1", "2"],
      ] {
      invoke(exe, env, bad, code=2) |> ignore
    }
    assert_false(@fs.exists(root + "/db") || @fs.exists(root + "/.local"))
    let (code, help, _) = run(["mac", "settings", "--help"], tools=false)
    assert_eq(code, 0)
    assert_true(help.contains("dockhand mac settings open sharing"))
    assert_true(help.contains("Screen Sharing") && help.contains("unlock"))
  })
}

///|
async test "Settings restricts navigation and changes to a reviewed Dock control" {
  service_fixture("Linux", (exe, _, env) => {
    let settings = ["mac", "settings"]
    for
      page in [
        "screen-recording", "remote-desktop", "accessibility", "automation", "full-disk-access",
        "dock",
      ] {
      assert_eq(
        field(invoke(exe, env, [..settings, "open", page]), "status"),
        "unsupported",
      )
    }
    let token = "1234." + "a".repeat(64)
    for
      bad in [
        ["set", "dock", "animate", "on"],
        ["set", "dock", "animate", "on", "--server"],
        ["set", "dock", "allow", "on", token],
        ["set", "dock", "animate", "on", token, "--server", "invalid"],
        ["set", "accessibility", "animate", "on", token],
        ["set", "dock", "animate", "click", token],
      ] {
      invoke(exe, env, [..settings, ..bad], code=2) |> ignore
    }
  })
}
