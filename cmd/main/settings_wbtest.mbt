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
    assert_true(
      help.contains("dockhand here screen") && help.contains("Tailhopper"),
    )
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
      op in [
        ["view", "dock"],
        ["set", "dock", "animate", "on", token],
        ["set", "dock", "animate", "off", token, "--dry-run"],
      ] {
      assert_eq(
        field(invoke(exe, env, [..settings, ..op]), "status"),
        "unsupported",
      )
    }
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
    // Only the handoff names a page to open. A recheck stays a read.
    let target = ["ScreenCapture", "/opt/agent"]
    let handoff = invoke(exe, env, [..settings, "handoff", ..target])
    assert_eq(
      field(handoff, "open"),
      "dockhand mac settings open screen-recording",
    )
    let recheck = invoke(exe, env, ["mac", "permission", ..target])
    assert_eq(field(recheck, "reason"), "unsupported")
    assert_false(recheck.stringify().contains("settings open"))
  })
}

///|
async test "privacy handoff rereads one bundle without inferring consent from a visit or cancellation" {
  let root = @tempdir.make("dockhand-handoff-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  @fs.write_text(root + "/modern", "")
  let app = "org.example.Agent"
  let args = ["mac", "settings", "handoff", "ScreenCapture", app]
  let recheck = ["mac", "permission", "ScreenCapture", app]
  @fs.write_text(root + "/ScreenCapture", "1 denied\n")
  let pending = invoke(exe, env, args)
  assert_eq(field(pending, "status"), "not_granted")
  assert_eq(
    field(pending, "open"),
    "dockhand mac settings open screen-recording",
  )
  assert_eq(field(pending, "resume"), "dockhand " + recheck.join(" "))
  assert_true(pending.stringify().contains("Screen Sharing"))
  assert_true(pending.stringify().contains("dockhand here --help"))
  // No response, or closing the sheet, leaves the same observation.
  assert_eq(invoke(exe, env, args), pending)
  assert_eq(field(invoke(exe, env, recheck), "status"), "not_granted")
  for
    (reply, expected) in [
      ("2 limited", "limited"),
      ("1 private", "unavailable"),
      ("0 granted", "granted"),
    ] {
    @fs.write_text(root + "/ScreenCapture", reply + "\n")
    let data = invoke(exe, env, args)
    assert_eq(field(data, "status"), expected)
    assert_eq(field(invoke(exe, env, recheck), "status"), expected)
    assert_false(data.stringify().contains("private"))
    if expected == "granted" {
      assert_false(data.stringify().contains("settings open"))
    }
  }
  // Input control belongs to the Screen Sharing agent's own page alone.
  let control = ["mac", "settings", "handoff", "PostEvent"]
  @fs.write_text(root + "/PostEvent", "1 denied\n")
  assert_eq(
    field(
      invoke(exe, env, [..control, "com.apple.screensharing.agent"]),
      "open",
    ),
    "dockhand mac settings open sharing",
  )
  let calls = @fs.read_text(root + "/calls")
  assert_true(
    calls.contains("tccutil list -s ScreenCapture -b org.example.Agent"),
  )
  assert_false(
    calls.contains("reset") ||
    calls.contains("sqlite") ||
    calls.contains("open "),
  )
  for
    bad in [
      [..args, "--server", "invalid"],
      [..control, app],
      ["mac", "settings", "handoff", "Unknown", app],
      ["mac", "settings", "approve", "ScreenCapture", app],
    ] {
    invoke(exe, env, bad, code=2) |> ignore
  }
  assert_eq(@fs.read_text(root + "/calls"), calls)
}

///|
async test "path targets and Remote Desktop never borrow a bundle answer" {
  let root = @tempdir.make("dockhand-path-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  @fs.write_text(root + "/modern", "")
  let path = root + "/my sender"
  @fs.write_text(path, "#!/bin/sh\ntouch \"$HOME/ran\"\n", permission=0o700)
  for prefix in [["mac", "settings", "handoff"], ["mac", "permission"]] {
    let data = invoke(exe, env, [..prefix, "ScreenCapture", path])
    assert_eq(field(data, "status"), "unavailable")
    assert_eq(field(data, "path"), path)
    // The test home is no login's own, so the file stays unverified: say how
    // to verify it and offer no page to grant it on.
    assert_eq(field(data, "reason"), "unverified_path")
    assert_true(data.stringify().contains("without links"))
    assert_false(data.stringify().contains("settings open"))
    assert_eq(
      field(data, "resume"),
      "dockhand mac permission ScreenCapture '" + path + "'",
    )
    let remote = invoke(
      exe,
      env,
      [..prefix, "RemoteDesktop", "org.example.Agent"],
    )
    assert_eq(field(remote, "status"), "unavailable")
    assert_eq(field(remote, "reason"), "unsupported")
    if prefix.length() == 3 {
      assert_eq(
        field(remote, "open"),
        "dockhand mac settings open remote-desktop",
      )
    }
    for bad in ["../sender", "/tmp/../sender", "/tmp/bad\nname", "--server"] {
      invoke(exe, env, [..prefix, "ScreenCapture", bad], code=2) |> ignore
    }
  }
  assert_false(@fs.exists(root + "/ran"))
  assert_false(@fs.read_text(root + "/calls").contains("tccutil"))
}
