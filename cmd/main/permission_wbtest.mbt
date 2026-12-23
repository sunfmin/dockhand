///|
async test "Mac checks prefer scoped tccutil answers to stale database grants" {
  let root = @tempdir.make("dockhand-tcc-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  @fs.write_text(root + "/modern", "")
  @fs.write_text(root + "/control", "")
  @fs.write_text(root + "/ScreenCapture", "0 granted\n")
  @fs.write_text(root + "/PostEvent", "1 denied\n")
  let result = invoke(exe, env, ["mac", "check", "desk"])
  assert_eq(status_of(result, "recording"), "ready")
  assert_eq(status_of(result, "control"), "pending")
  assert_false(@fs.read_text(root + "/calls").contains("kTCCServicePostEvent"))
  assert_false(@fs.exists(root + "/unexpected"))
}

///|
async test "a Mac permission query binds the service and bundle to the exit and output" {
  let root = @tempdir.make("dockhand-tcc-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  @fs.write_text(root + "/modern", "")
  let args = ["mac", "permission", "ScreenCapture", "org.example.App-2"]
  for
    (reply, expected) in [
      ("0 granted", "granted"),
      ("1 denied", "not_granted"),
      ("2 limited", "limited"),
      ("0 denied", "unavailable"),
      ("1 granted", "unavailable"),
      ("0 not granted", "unavailable"),
      ("2 private", "unavailable"),
    ] {
    @fs.write_text(root + "/ScreenCapture", reply + "\n")
    let data = invoke(exe, env, args)
    assert_eq(field(data, "status"), expected)
    assert_eq(field(data, "resume"), "dockhand " + args.join(" "))
    assert_false(data.stringify().contains("private"))
  }
  let calls = @fs.read_text(root + "/calls")
  assert_true(
    calls.contains("tccutil list -s ScreenCapture -b org.example.App-2\n"),
  )
  for
    bad in [
      ["ScreenCaptur", "org.example.app"],
      ["ScreenCapture", "org.'test"],
      ["PostEvent", "--help"],
      ["ScreenCapture", ""],
    ] {
    invoke(exe, env, ["mac", "permission", ..bad], code=2) |> ignore
  }
  assert_eq(@fs.read_text(root + "/calls"), calls)
  assert_false(calls.contains("sqlite3"))
  assert_false(@fs.exists(root + "/unexpected"))
}

///|
async test "agent permissions are scoped by bundle and cannot establish daemon full disk access" {
  let root = @tempdir.make("dockhand-tcc-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  @fs.write_text(root + "/modern", "")
  for
    service in [
      "Accessibility", "SystemPolicyAllFiles", "ListenEvent", "AppleEvents", "Camera",
      "Microphone", "SystemPolicyDesktopFolder", "SystemPolicyDocumentsFolder", "SystemPolicyDownloadsFolder",
    ] {
    @fs.write_text(root + "/" + service, "0 granted\n")
    let data = invoke(exe, env, [
      "mac", "permission", service, "org.example.agent",
    ])
    assert_eq(field(data, "service"), service)
    assert_eq(field(data, "status"), "granted")
  }
  assert_eq(
    status_of(invoke(exe, env, ["mac", "check", "desk"]), "full_disk"),
    "pending",
  )
}

///|
async test "reset-only Macs read plain SQLite values and never guess at unrelated apps" {
  let root = @tempdir.make("dockhand-legacy-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  @fs.write_text(root + "/recording", "")
  let args = ["mac", "permission", "ScreenCapture"]
  assert_true(
    invoke(exe, env, [..args, "com.apple.screensharing.agent"])
    is { "source": "sqlite", "status": "granted", .. },
  )
  assert_true(
    invoke(exe, env, [..args, "org.example.app"])
    is { "status": "unavailable", "reason": "unsupported", .. },
  )
  let calls = @fs.read_text(root + "/calls")
  assert_false(
    calls.contains("tccutil list") || calls.contains("org.example.app"),
  )
}

///|
async test "TCC timeouts, errors and malformed capabilities cannot reuse a grant" {
  let root = @tempdir.make("dockhand-tcc-")
  defer @fs.remove(root, recursive=true)
  let env = mac_fixture(root)
  let exe = binary()
  let args = [
    "mac", "permission", "ScreenCapture", "com.apple.screensharing.agent",
  ]
  @fs.write_text(root + "/recording", "")
  for
    script in [
      "echo 'private denied' >&2; exit 1", "echo 'unknown interface'; exit 64", "if [ \"$1\" = --info ]; then echo 'list -s SERVICE -b BUNDLE_ID'; exit 64; fi\necho granted; echo 'private access denied' >&2",
      "if [ \"$1\" = --info ]; then echo 'list -s SERVICE -b BUNDLE_ID'; exit 64; fi\necho granted; exec /bin/sleep 30",
    ] {
    @fs.write_text(root + "/tccutil", "#!/bin/sh\n" + script + "\n")
    let answer = invoke(exe, env, args)
    assert_eq(field(answer, "status"), "unavailable")
    if script.contains("sleep") {
      assert_eq(field(answer, "reason"), "timeout")
    }
    assert_false(answer.stringify().contains("private"))
  }
  env["PATH"] = root
  @fs.remove(root + "/tccutil")
  assert_eq(field(invoke(exe, env, args), "status"), "unavailable")
  assert_false(@fs.read_text(root + "/calls").contains("sqlite3"))
}
