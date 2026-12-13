///|
async test "diagnose stays unknown without tools or API access and opens no store" {
  let root = @fs.tmpdir(prefix="dockhand-read-")
  defer @fs.remove(root, recursive=true)
  let result = @process.run(
    binary(),
    ["network", "diagnose", "private-peer"],
    inherit_env=false,
    extra_env={ "HOME": root, "PATH": root },
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq((result.exit_code, result.stderr_text()), (0, ""))
  assert_false(result.stdout_text().contains("private-peer"))
  guard @json.parse(result.stdout_text())
    is {
      "observations": {
        "kind": "dockhand.observations",
        "version": 1,
        "hosts": [{ "tailscale": "unavailable", "rex": "unavailable", .. }],
        ..
      },
      "directions": Array(rows),
      ..
    } else {
    fail("missing observations")
  }
  assert_eq(rows.length(), 4)
  for row in rows {
    assert_true(row is { "path": "unknown", .. })
  }
  assert_false(@fs.exists("\{root}/.local"))
}

///|
async test "replay separates asymmetric payload from counters and requires both VPN legs for DIRECT" {
  let root = @fs.tmpdir(prefix="dockhand-replay-")
  defer @fs.remove(root, recursive=true)
  let file = "\{root}/observations"
  let exe = binary()
  let rows : Array[Json] = []
  fn add(id, side, source, measure, path, value) {
    rows.push({
      "id": Json::number(id),
      "side": Json::string(side),
      "source": Json::string(source),
      "node": "rex",
      "a_port": 4100,
      "b_port": 5200,
      "start_ms": Json::number(id * 10),
      "end_ms": Json::number(id * 10 + 10),
      "measure": Json::string(measure),
      "path": Json::string(path),
      "value": Json::number(value),
    })
  }
  async fn replay_case() {
    let data : Json = {
      "kind": "dockhand.observations",
      "version": 1,
      "start_ms": 10,
      "end_ms": 50,
      "hosts": [],
      "samples": Json::array(rows),
    }
    @fs.write_text(file, data.stringify())
    let (code, out, err) = run(["network", "replay", file], exe~)
    assert_eq((code, err), (0, ""), msg=out)
    @json.parse(out)
  }
  add(1, "a", "a", "payload", "udp", 310)
  add(1, "b", "b", "payload", "direct", 205)
  add(1, "a", "a", "to_vpn", "unknown", 340)
  add(2, "a", "a", "payload", "derp", 230)
  add(3, "a", "a", "probe", "direct", 12)
  add(4, "a", "a", "probe", "direct", -1)
  add(5, "a", "b", "payload", "direct", 20)
  let partial = replay_case()
  assert_false(partial.stringify().contains("DIRECT"))
  add(1, "a", "relay", "from_vpn", "unknown", 320)
  let report = replay_case()
  guard report is { "directions": Array(directions), .. } else {
    fail("missing directions")
  }
  assert_true(
    directions.any(r => {
      r
      is {
        "node": "rex",
        "from": "a",
        "path": "varying",
        "outside": 1,
        "probes_sent": 2,
        "probes_lost": 1,
        "events": [
          { "path": "udp", "vpn": "detour", .. },
          { "path": "derp", .. },
          { "path": "unknown", .. },
          ..,
        ],
        ..
      }
    }),
    msg=report.stringify(),
  )
  assert_true(
    directions.any(r => {
      r is { "node": "rex", "from": "b", "path": "direct", .. }
    }),
  )
  assert_true(report.stringify().contains("DIRECT"))
}

///|
/// The same local dependencies serve preflight and the read-only commands.
async fn local_tools(root : String) -> Unit {
  let script = @fs.read_text("tests/fake/local-tools")
  for
    name in [
      "rex", "tailscale", "optokens", "lsof", "upnpc", "sysctl", "conntrack", "iperf3",
      "ip", "route",
    ] {
    @fs.write_text("\{root}/\{name}", script, permission=0o700)
  }
}

///|
async test "local status projects metadata and counters without disclosing identities or inferring payload" {
  let root = @fs.tmpdir(prefix="dockhand-local-")
  defer @fs.remove(root, recursive=true)
  local_tools(root)
  let exe = binary()
  async fn read(args) {
    let r = @process.run(
      exe,
      args,
      inherit_env=false,
      extra_env={
        "HOME": root,
        "PATH": root,
        "REX_SERVER": "private",
        "DOCKHAND_OPERATOR_TOKEN": "private",
      },
      stdout=Collect,
      stderr=Collect,
    )
    assert_eq((r.exit_code, r.stderr_text()), (0, ""))
    for
      secret in [
        "private", "hidden", "desk", "192.0.2", "\"second\"", "ASSURED",
      ] {
      assert_false(r.stdout_text().contains(secret), msg=secret)
    }
    @json.parse(r.stdout_text())
  }
  let args = [
    "network", "diagnose", "desk", "--side", "b", "--relay-port", "5300",
  ]
  let live = read(args)
  guard live is { "observations": data, "directions": Array(paths), .. } &&
    data
    is {
      "hosts": [
        {
          "side": "b",
          "peer": "online",
          "endpoint": 5200,
          "tx_bytes": 180,
          "rx_bytes": 90,
          "active": true,
          "rex": "running",
          "system_udp": [4100],
          "rex_udp": [4200],
          "forwarding": true,
          "connections": 1,
          "translated_ports": [4100],
          "original_bytes": 140,
          "reply_bytes": 70,
          "mappings": [_, { "external": 6200, "internal": 4200, .. }],
          ..
        },
      ],
      ..
    } else {
    fail(live.stringify())
  }
  assert_true(paths.all(p => p is { "path": "unknown", .. }))
  let file = "\{root}/observations"
  @fs.write_text(file, data.stringify())
  assert_eq(read(["network", "replay", file]), live)
  assert_eq(read(["doctor"]), { "findings": [] })
  assert_true(
    read(["report"]) is { "network": { "system_udp": [4100], .. }, .. },
  )
  @fs.write_text("\{root}/lsof", "#!/bin/sh\necho 'n*:6100'\n")
  let broken = read(["doctor"]).stringify()
  assert_true(
    broken.contains("port drift") && broken.contains("no local UPnP mapping"),
    msg=broken,
  )
  @fs.write_text(
    "\{root}/upnpc",
    "#!/bin/sh\necho 'Local LAN ip address : 192.0.2.1'\n",
  )
  @fs.write_text(
    "\{root}/tailscale",
    "#!/bin/sh\necho 'access denied private' >&2\nexit 1\n",
  )
  @fs.write_text("\{root}/conntrack", "#!/bin/sh\nexit 1\n")
  let denied = read(args)
  assert_true(
    denied
    is {
      "observations": {
        "hosts": [{ "tailscale": "denied", "peer": "unknown", .. }],
        ..
      },
      ..
    },
  )
  assert_true(denied.stringify().contains("mappings unknown"))
  assert_false(denied.stringify().contains("no local UPnP mapping"))
  assert_true(denied.stringify().contains("accounting unknown"))
}

///|
async test "system UDP combines only verified listeners from successful backend probes" {
  let root = @fs.tmpdir(prefix="dockhand-udp-")
  defer @fs.remove(root, recursive=true)
  let exe = binary()
  let env = { "HOME": root, "PATH": root }
  // Keep the executables fixed. Only the two backend replies vary between
  // completed observations. Rex gives doctor a dependency and a separate PID.
  @fs.write_text(
    root + "/rex",
    @fs.read_text("tests/fake/local-tools"),
    permission=0o700,
  )
  @fs.write_text(
    root + "/lsof",
    (
      #|#!/bin/sh
      #|case "$*" in
      #|  '-nP -a -c tailscaled -iUDP -Fn') . "$HOME/daemon" ;;
      #|  '-nP -a -c IPNExtension -iUDP -Fn') . "$HOME/extension" ;;
      #|  '-nP -a -p 42 -iUDP -Fn') echo 'n*:4200' ;;
      #|  *) exit 2 ;;
      #|esac
    ),
    permission=0o700,
  )
  async fn sample(daemon : String, extension : String) {
    @fs.write_text(root + "/daemon", daemon + "\n")
    @fs.write_text(root + "/extension", extension + "\n")
    let result = invoke(exe, env, ["network", "diagnose", "desk"])
    assert_false(result.stringify().contains("private"))
    assert_false(result.stringify().contains("192.0.2"))
    guard result is { "observations": { "hosts": [Object(host)], .. }, .. } else {
      fail(result.stringify())
    }
    host.get("system_udp")
  }
  let extension = "printf '%s\\n' p38 'n*:41641' 'n*:41641' 'n*:12->192.0.2.1:34'"
  let denied = "echo 'n*:9999'; echo 'private permission denied' >&2; exit 1"
  assert_eq(sample("exit 1", extension), Some([41641]))
  assert_eq(sample(denied, extension), Some([41641]))
  assert_eq(
    sample(
      "printf '%s\\n' 'n[::1]:41641' 'n192.0.2.3:5100' 'n[::1]:6100'", extension,
    ),
    Some([5100, 6100, 41641]),
  )
  assert_eq(sample("exit 1", "exit 1"), None)
  assert_eq(sample(denied, "echo 'n*:9998'; exit 2"), None)
  assert_eq(
    sample(
      "printf '%s\\n' 'noise:123' 'n*:0' 'n*:65536' 'n*:bad' 'n*:+42'", "echo 'n*:12->192.0.2.1:34'",
    ),
    None,
  )
  assert_true(
    invoke(exe, env, ["report"])
    is { "network": { "system_udp": { "reason": "unknown", .. }, .. }, .. },
  )
  assert_true(
    invoke(exe, env, ["doctor"])
    .stringify()
    .contains("system UDP sockets unknown"),
  )
}

///|
/// Sample clocks differ between local and authenticated reads.
fn without_clock(answer : Json) -> Json raise {
  guard answer is { "observations": Object(bundle), .. } &&
    bundle.get("hosts") is Some(Array([Object(host)])) else {
    fail("missing sample")
  }
  let timed = [bundle, host]
  guard answer is { "directions": Array(rows), .. } else {
    fail("no directions")
  }
  for row in rows {
    guard row is { "snapshots": [Object(sample)], .. } else {
      fail("no source")
    }
    timed.push(sample)
  }
  for key in ["start_ms", "end_ms"] {
    for obj in timed {
      assert_true(obj.get(key) is Some(Number(_, ..)))
      obj.remove(key)
    }
  }
  answer
}

///|
async test "refuse unrecognized network inputs with actionable faults" {
  let root = @fs.tmpdir(prefix="dockhand-invalid-")
  defer @fs.remove(root, recursive=true)
  let exe = binary()
  let file = "\{root}/input"
  let valid = "{\"kind\":\"dockhand.observations\",\"version\":1,\"start_ms\":1,\"end_ms\":2,\"hosts\":[],\"samples\":[]}"
  for
    (input, code, fault) in [
      ("{", 14, "bad_input"),
      (
        valid.replace_all(old="observations", new="credentials"),
        33,
        "unknown_kind",
      ),
      (
        valid.replace_all(old="version\":1", new="version\":2"),
        34,
        "unknown_version",
      ),
      (
        valid.replace_all(
          old="\"hosts\"",
          new="\"secret\":\"private\",\"hosts\"",
        ),
        35,
        "unknown_field",
      ),
      (valid.replace_all(old="end_ms\":2", new="end_ms\":1"), 14, "bad_input"),
    ] {
    @fs.write_text(file, input)
    let (status, out, err) = run(["network", "replay", file], exe~)
    let body = @json.parse(out)
    assert_eq((status, fault_code(body), err), (code, fault, ""))
    assert_false(out.contains("private"))
    assert_true(
      body is { "faults": [{ "fix": String(fix), .. }], .. } &&
      fix.contains("dockhand"),
    )
  }
  for
    args in [
      ["diagnose", "desk", "--side", "c"],
      ["diagnose", "desk", "--relay-port", "65536"],
      ["diagnose", "desk", "--relay-port", "text"],
      ["replay", file, "--side", "a"],
    ] {
    let (code, out, _) = run(["network", ..args], exe~)
    assert_eq((code, fault_code(@json.parse(out))), (2, "usage"))
  }
}

///|
async test "a stalled daemon times out without losing independent readings" {
  let root = @fs.tmpdir(prefix="dockhand-stall-")
  defer @fs.remove(root, recursive=true)
  local_tools(root)
  @fs.write_text("\{root}/stall", "")
  @fs.write_text("\{root}/tailscale", "#!/bin/sh\nexec /bin/sleep 10\n")
  let r = @process.run(
    binary(),
    ["network", "diagnose", "desk"],
    inherit_env=false,
    extra_env={ "HOME": root, "PATH": root },
    stdout=Collect,
    stderr=Collect,
  )
  assert_eq((r.exit_code, r.stderr_text()), (0, ""))
  assert_true(
    @json.parse(r.stdout_text())
    is {
      "observations": {
        "hosts": [
          {
            "tailscale": "timeout",
            "system_udp": [4100],
            "rex": "running",
            "rex_udp": [4200],
            ..
          },
        ],
        ..
      },
      ..
    },
    msg=r.stdout_text(),
  )
}

///|
/// More than a pipe buffer on either stream. Waiting before reading, or
/// reading one stream through EOF before starting the other, would stall.
async test "a probe drains both full pipes before its deadline" {
  let root = @fs.tmpdir(prefix="dockhand-pipes-")
  defer @fs.remove(root, recursive=true)
  local_tools(root)
  @fs.write_text(
    "\{root}/tailscale",
    (
      #|#!/bin/sh
      #|/usr/bin/head -c 262144 /dev/zero >&2
      #|/usr/bin/head -c 262144 /dev/zero | /usr/bin/tr '\000' ' '
      #|echo '{"BackendState":"Running","CurrentTailnet":{"StableID":"net"},"Self":{"ID":"first"},"Peer":{}}'
    ),
  )
  let result = invoke(binary(), { "HOME": root, "PATH": root }, [
    "network", "diagnose", "desk",
  ])
  assert_true(
    result
    is { "observations": { "hosts": [{ "tailscale": "running", .. }], .. }, .. },
    msg=result.stringify(),
  )
}
