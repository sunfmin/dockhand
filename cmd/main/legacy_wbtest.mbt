///|
async test "legacy inventory never approves retirement or initializes a store" {
  service_fixture("Darwin", (exe, root, env) => {
    let agents = root + "/Library/LaunchAgents"
    @fs.mkdir(agents, recursive=true)
    let job = agents + "/orca-studio.rex-udp-relay.plist"
    @fs.write_text(job, "keep")
    let inventory = invoke(exe, env, ["legacy"])
    guard inventory
      is {
        "retire": False,
        "legacy": Array(rows),
        "intent": Null,
        "relay_units": Null,
        "renewers": { "rex": True, .. },
        "versions": { "dockhand": String(build), .. },
        ..
      } else {
      fail(inventory.stringify())
    }
    let decoded : @core.Answer = @json.from_json(inventory)
    assert_eq(ToJson::to_json(decoded), inventory)
    assert_true(build.has_prefix("0.1.0"))
    let sources = []
    for row in rows {
      let source = field(row, "source")
      sources.push(source)
      assert_true(row is { "retire": False, "legacy_version": Null, .. })
      assert_eq(field(row, "dockhand"), build)
      for key in ["requires", "verify", "gap", "rollback", "duty"] {
        assert_true(field(row, key) != "")
      }
      if source.contains("orca-server") {
        assert_eq(field(row, "acceptance"), "excluded")
        assert_eq(field(row, "command"), "")
      } else {
        assert_eq(field(row, "acceptance"), "pending")
        let command = field(row, "command")
        match source {
          "mac-host/scripts/where-is-the-user.sh" =>
            assert_eq(command, "here status")
          "mac-host/scripts/homebrew.sh" => assert_eq(command, "tools path")
          "mac-host/scripts/mihomo.sh" => assert_eq(command, "proxy legacy")
          "mac-host/scripts/ssh-back.sh" => {
            assert_eq(command, "back setup")
            assert_true(field(row, "verify").contains("back status"))
            assert_true(field(row, "rollback").contains("back remove"))
          }
          _ => ()
        }
        let words = command.split(" ").collect()
        let help = test_manual.help.command_help(words[0].to_owned())
        if words.length() > 1 {
          assert_true(help.contains(words[1]), msg=source)
        }
      }
    }
    for
      path in [
        "hexnode/00-machine-setup.sh", "hexnode/20-tailscale.sh", "ssh/root/10-machine.sh",
        "ssh/root/20-hexnode-profile.sh", "ssh/root/30-add-user.sh", "ssh/root/35-orca-server.sh",
        "ssh/root/40-remove-user.sh", "ssh/root/45-move-home.sh", "ssh/root/50-report.sh",
        "relay/10-udp-forward.sh", "relay/15-rex-forward.sh", "relay/20-derper.sh",
        "mac-host/scripts/homebrew.sh", "mac-host/scripts/mihomo.sh", "mac-host/scripts/orca-server.sh",
        "mac-host/scripts/ssh-back.sh", "mac-host/scripts/where-is-the-user.sh",
        "per-user/rex-udp-relay",
      ] {
      assert_true(sources.contains(path), msg=path)
    }
    let refused = invoke(
      exe,
      env,
      ["mapping", "import", "rex", "--dry-run"],
      code=32,
    )
    assert_true(refused.stringify().contains("dockhand legacy"))
    assert_eq(@fs.read_text(job), "keep")
    assert_false(@fs.exists(root + "/.local"))
    assert_false(@fs.exists(root + "/writes"))
  })
}

///|
async test "legacy reads the serving account with owner authority" {
  with_served(s => {
    let via = ["--server", s.url]
    let inventory = answered([..via, ..s.access, "legacy"])
    assert_true(
      inventory
      is {
        "relay_units": { "ts-derper.service": "unknown", .. },
        "renewers": { "rex": Null, .. },
        "intent": { "rex": { "port": -1, .. }, .. },
        ..
      },
      msg=inventory.stringify(),
    )
    let token = credential(s.here[1], "observer", "viewer")
    let denied = ran([..via, "@credential", token, "legacy"])
    assert_eq(fault_code(denied.1), "role_needed")
    let blocked = ran(
      [..via, ..s.access, "mapping", "import", "rex", "--dry-run"],
    )
    assert_eq(blocked.0, 32)
    assert_true(blocked.1.stringify().contains("mapping inspect rex"))
  })
}
