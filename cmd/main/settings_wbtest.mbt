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
