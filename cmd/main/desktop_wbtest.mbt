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

///|
/// The isolated reader accepts only the account's own home, so this one runs
/// under the real HOME. Its tools write nothing, and only their answers are
/// asserted, never what the host's own session shows.
async test "observed desktop status names each missing enrollment and grant with its recovery step" {
  let root = @tempdir.make("dockhand-desktop-")
  defer @fs.remove(root, recursive=true)
  let env = { "HOME": @env.get_env_var("HOME").unwrap(), "PATH": root }
  let exe = binary()
  async fn tool(name : String, script : String) {
    @fs.write_text(root + "/" + name, "#!/bin/sh\n" + script, permission=0o700)
  }
  tool("uname", "echo Darwin\n")
  tool(
    "tccutil",
    (
      #|case "$*" in
      #|  --info) echo 'list -s SERVICE -b BUNDLE_ID' >&2; exit 64 ;;
      #|  'list -s ScreenCapture -b com.apple.screensharing.agent') echo granted ;;
      #|  *) echo denied; exit 1 ;;
      #|esac
      #|
    ),
  )
  for
    (reply, mdm) in [
      ("MDM enrollment: No", "not_enrolled"),
      ("private", "unknown"),
      ("MDM enrollment: Yes (User Approved)", "enrolled"),
    ] {
    tool("profiles", "echo '\{reply}'\n")
    let data = invoke(exe, env, ["mac", "desktop", "status"])
    guard data
      is {
        "status": "observed",
        "mdm": String(found),
        "permissions": { "recording": "granted", "control": "not_granted", .. },
        "next": steps,
        ..
      } else {
      fail(data.stringify())
    }
    assert_eq(found, mdm)
    let steps = steps.stringify()
    assert_eq(steps.contains("Finish Hexnode enrollment"), mdm != "enrolled")
    assert_true(steps.contains("dockhand mac permission PostEvent"))
    assert_false(steps.contains("dockhand mac permission ScreenCapture"))
  }
}
