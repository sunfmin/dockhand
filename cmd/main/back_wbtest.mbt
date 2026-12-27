///|
test "return SSH parses the holder verbs and has no operator route" {
  let manual = test_manual.help
  guard manual.parse([
      "back", "setup", "ana@studio", "--port", "20295", "--apply",
    ])
    is Run(Back, args) else {
    fail("expected back setup")
  }
  assert_eq(value(args, "verb"), "setup")
  assert_eq(value(args, "target"), "ana@studio")
  assert_eq(value(args, "port"), "20295")
  assert_true(flag(args, "apply"))
  for
    rest in [
      ["status"],
      ["remove", "ana@studio", "--dry-run"],
      ["tunnel", "ana@studio", "20296", "--apply"],
      ["enable", "ana@studio", "20296", "2222", "--authorize"],
      ["receive", "20296", "--authorize"],
      ["status", "20296"],
      ["revoke", "20296", "--confirm", "id"],
    ] {
    assert_true(manual.parse(["back", ..rest]) is Run(Back, _))
  }
  assert_true(manual.parse(["back", "delete"]) is Refused(_))
  assert_false(test_manual.paths.any(p => p.has_prefix("/back/")))
}

///|
async test "return SSH explains both lifetimes and refuses operator flags and a substituted home" {
  let (code, page, _) = run(["back", "--help"], tools=false)
  assert_eq(code, 0)
  for
    term in [
      "back setup", "--port", "DEV_PORT_BASE", "--apply", "--dry-run", "ssh-back.sh",
      "back status", "back remove", "back enable", "back receive", "back revoke",
      "LocalHostName", "127.0.0.1:2222", "LaunchAgent",
    ] {
    assert_true(page.contains(term), msg=term)
  }
  let setup = ["back", "setup", "ana@invalid", "--apply"]
  for
    args in [
      setup,
      ["back", "status"],
      ["back", "remove", "ana@invalid", "--apply"],
      ["back", "tunnel", "ana@invalid", "20296", "--apply"],
    ] {
    let (code, out, err) = run(args, tools=false)
    assert_eq((code, err), (1, ""), msg=out)
    assert_true(@json.parse(out) is { "error": "holder_unavailable", .. })
  }
  for flags in [["--server", "http://127.0.0.1:1"], ["--db", "unused"]] {
    for argv in [[..flags, ..setup], [..setup, ..flags]] {
      let (code, out, _) = run(argv, tools=false)
      assert_eq(code, 2, msg=out)
    }
  }
}
