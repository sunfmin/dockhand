///|
async test "desktop status stays local and reports missing platform or holder evidence" {
  let args = ["mac", "desktop", "status"]
  service_fixture("Linux", (exe, root, env) => {
    assert_true(
      invoke(exe, env, args)
      is { "mac": "desktop", "status": "unsupported", "fix": String(_), .. },
    )
    managers(root, "Darwin")
    assert_true(
      invoke(exe, env, args)
      is { "mac": "desktop", "status": "unavailable", "fix": String(_), .. },
    )
    assert_false(@fs.exists(root + "/.local"))
  })
}

///|
async test "local desktop and permission commands give full help and reject server or store arguments" {
  for verb in ["permission", "desktop"] {
    let (code, text, _) = run(["mac", verb, "--help"], tools=false)
    assert_eq(code, 0)
    assert_true(text.contains("dockhand mac desktop status"))
    assert_true(
      text.contains(
        "dockhand mac permission ScreenCapture com.apple.screensharing.agent",
      ),
    )
    assert_true(
      text.contains("Accessibility") && text.contains("SystemPolicyAllFiles"),
    )
    let args = if verb == "desktop" {
      ["mac", verb, "status"]
    } else {
      ["mac", verb, "ScreenCapture", "org.example.app"]
    }
    for option in ["--server", "--db"] {
      for bad in [[option, "invalid", ..args], [..args, option, "invalid"]] {
        let (code, out, _) = run(bad, tools=false)
        assert_eq(code, 2, msg=out)
      }
    }
  }
}
