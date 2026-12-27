///|
async test "return SSH sends raw verbs only to the holder and has no operator route" {
  assert_false(
    test_manual.paths.any(p => p == "/back" || p.has_prefix("/back/")),
  )
  for
    rest in [
      ["setup", "ana@invalid", "--port=20295", "--apply"],
      ["setup", "ana@invalid", "--apply", "--port", "20295"],
      ["enable", "ana@invalid", "20296", "2222", "--authorize"],
      ["receive", "20296", "--authorize"],
      ["status", "20296"],
      ["revoke", "20296", "--confirm", "id"],
      ["delete"],
    ] {
    let (code, out, err) = run(["back", ..rest], tools=false)
    assert_eq((code, err), (1, ""), msg=out)
    assert_true(@json.parse(out) is { "error": "holder_unavailable", .. })
  }
}

///|
async test "return SSH explains both lifetimes and refuses operator flags and a substituted home" {
  let (code, page, _) = run(["back", "--help"], tools=false)
  assert_eq(code, 0)
  for args in [["back"], ["back", "setup", "--help"], ["back", "remove", "-h"]] {
    assert_eq(run(args, tools=false), (0, page, ""))
  }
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
  for
    flags in [
      ["--server", "http://127.0.0.1:1"],
      ["--db", "unused"],
      ["--server=http://127.0.0.1:1"],
      ["--db=unused"],
    ] {
    for
      argv in [
        [..flags, ..setup],
        [..setup, ..flags],
        [..flags, "back"],
        ["back", ..flags],
      ] {
      let (code, out, _) = run(argv, tools=false)
      assert_eq(code, 2, msg=out)
    }
  }
}
