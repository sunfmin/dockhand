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
  let script =
    #|#!/bin/sh
    #|[ "$1" = --help ] && exit 0
    #|[ -z "$REX_SERVER$DOCKHAND_OPERATOR_TOKEN" ] || exit 2
    #|case "${0##*/} $*" in
    #|  'tailscale status --json') echo '{"BackendState":"Running","CurrentTailnet":{"StableID":"private"},"Self":{"ID":"first","Addrs":["192.0.2.1:4100"]},"Peer":{"k":{"ID":"second","HostName":"desk","Active":true,"Online":true,"CurAddr":"192.0.2.2:5200","TxBytes":180,"RxBytes":90,"Relay":"hidden"}}}' ;;
    #|  'rex --autostart=false --timeout 1s server status --json') echo '{"endpoint":"unix:///private","pid":42,"tailscale":{"state":"running","account":{"login_name":"private"}}}' ;;
    #|  'lsof -nP -a -c tailscaled -c IPNExtension -iUDP -Fn') echo 'n*:4100' ;;
    #|  'lsof -nP -a -p 42 -iUDP -Fn') printf '%s\n' 'n*:4200' 'n*:4200' 'n*:4300->192.0.2.3:8000' ;;
    #|  'upnpc -l') printf '%s\n' 'Local LAN ip address : 192.0.2.1' ' 0 UDP  4100->192.0.2.1:4100 private' ' 1 UDP  6200->192.0.2.1:4200 private' 'GetGenericPortMappingEntry() returned 713 (SpecifiedArrayIndexInvalid)' ;;
    #|  'sysctl -n net.ipv4.ip_forward') echo 1 ;;
    #|  'conntrack -L -p udp --dport 5300') echo 'udp 17 80 src=192.0.2.2 dst=192.0.2.1 sport=5200 dport=5300 packets=2 bytes=140 src=192.0.2.3 dst=192.0.2.1 sport=4100 dport=5000 packets=1 bytes=70 [ASSURED]' ;;
    #|  *) exit 1 ;;
    #|esac
  for
    name in [
      "rex", "tailscale", "optokens", "lsof", "upnpc", "sysctl", "conntrack",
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
          { "tailscale": "timeout", "rex": "running", "rex_udp": [4200], .. },
        ],
        ..
      },
      ..
    },
  )
}
