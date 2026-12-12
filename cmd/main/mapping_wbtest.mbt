///|
async test "only reviewed handoff enables lease maintenance" {
  service_fixture("Linux", (exe, _, env) => {
    let args = [
      "mapping", "handoff", "tailscale", "--port", "62271", "--psid", "51",
    ]
    let preview = invoke(exe, env, [..args, "--dry-run"])
    assert_true(preview is { "changed": True, "undo": Null, .. })
    assert_true(
      invoke(exe, env, ["mapping", "inspect", "tailscale"])
      is { "enabled": False, "reachable": Null, .. },
    )
  })
}

///|
async test "two schedulers follow managed UDP listeners and verify finite router leases" {
  service_fixture("Darwin", (exe, root, env) => {
    apply_service(exe, env, ["install"]) |> ignore
    rex_tools(root)
    apply_rex(exe, env, ["install"]) |> ignore
    let result = @process.run(
      "python3",
      ["-I", "tests/mapping-contract", exe, root],
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    assert_eq(
      result.exit_code,
      0,
      msg=result.stderr_text() + result.stdout_text(),
    )
  })
}

///|
async test "served mapping handoff binds the credential and revision" {
  with_served(s => {
    let args = ["--server", s.url, ..s.access, "mapping"]
    let handoff = [..args, "handoff", "tailscale"]
    let wrong = ran([..handoff, "--port", "4200", "--psid", "51"])
    assert_eq(wrong.0, 2)
    assert_true(field(wrong.1, "error").contains("PSID"))
    let id = field(answered(handoff), "plan_id")
    let second = credential(s.here[1], "mapping-owner", "owner")
    assert_eq(
      ran([
        "--server",
        s.url,
        "@credential",
        second,
        "mapping",
        "handoff",
        "tailscale",
        "--confirm",
        id,
      ]).0,
      29,
    )
    let next = reviewed_command([..handoff, "--port", "4100"])
    assert_true(answered(next) is { "changed": True, .. })
    assert_eq(ran([..handoff, "--confirm", id]).0, 32)
    assert_true(
      answered([..s.here, "mapping", "inspect", "tailscale"])
      is { "port": 4100, "revision": "1", .. },
    )
  })
}

///|
async test "adding leases to schema eight preserves pending relay recovery" {
  with_store(db => {
    let previous = @db.open(db, migrations=@core.migrations[:8].to_owned())
    previous.write(dry_run=false, tx => {
      tx.execute("UPDATE relay SET revision=4,pending='prior'", [])
    })
    |> ignore
    previous.close()
    let current = @db.open(db, migrations=@core.migrations)
    defer current.close()
    current.read(tx => {
      let saved = tx.query("SELECT revision,pending FROM relay", [])[0]
      assert_eq((saved.int(0), saved.text(1)), (4, "prior"))
      assert_true(tx.query("SELECT 1 FROM udp_leases", []).is_empty())
    })
  })
}
