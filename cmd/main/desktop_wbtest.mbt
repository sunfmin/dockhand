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
