///|
/// A frozen clock and two independently observed ingress listeners.
let plan_input =
  #|{"kind":"dockhand.paths","version":1,"node":"rex","a_port":4100,"b_port":5200,"target":"11.0.0.3:6200","now_ms":900000,"can_publish":true,"test_a":true,"test_b":true,"restart":"none","previous":["west"],"published":[],"published_ms":0,"restarted_ms":0,"failed":false,
  #|"entries":[{"name":"west","endpoint":"11.0.0.1:4001","forward":"existing","since_ms":1,"inbound_ms":880000,"history":[{"at_ms":850000,"rtt_ms":110},{"at_ms":880000,"rtt_ms":115}]},
  #|{"name":"tokyo","endpoint":"11.0.0.2:4002","forward":"existing","since_ms":2,"inbound_ms":880000,"history":[{"at_ms":850000,"rtt_ms":22},{"at_ms":880000,"rtt_ms":24}]}],
  #|"samples":[{"source":"a","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":1,"start_ms":870000,"end_ms":871000,"measure":"payload","path":"west","value":100},
  #|{"source":"b","node":"rex","side":"b","a_port":4100,"b_port":5200,"id":1,"start_ms":870000,"end_ms":871000,"measure":"payload","path":"direct","value":200}]}

///|
async test "plan prefers measured Tokyo and keeps live alternatives" {
  let report = planned(binary(), plan_input)
  assert_true(
    report
    is {
      "preferred": "tokyo",
      "keep": ["direct", "tokyo", "west", "derp"],
      "next": {
        "action": "publish",
        "endpoints": ["11.0.0.2:4002", "11.0.0.1:4001"],
        ..
      },
      ..
    },
    msg=report.stringify(),
  )
}

///|
async fn planned(exe : String, input : String, status~ : Int32 = 0) -> Json {
  let root = @fs.tmpdir(prefix="dockhand-paths-")
  defer @fs.remove(root, recursive=true)
  let file = root + "/input"
  @fs.write_text(file, input)
  let (code, out, err) = run(["network", "plan", file], exe~)
  assert_eq((code, err), (status, ""), msg=out)
  let answer = @json.parse(out)
  let decoded : @core.Answer = @json.from_json(answer)
  let db = root + "/unused.db"
  let handled = @service.handle(Plan(paths=input), caller=@core.here, db~)
  assert_eq(decoded, handled)
  assert_false(@fs.exists(db))
  answer
}

///|
async test "publication requires inbound evidence and a two way baseline" {
  let exe = binary()
  let fresh = plan_input.replace(
    old="\"existing\",\"since_ms\":2,\"inbound_ms\":880000",
    new="\"absent\",\"since_ms\":0,\"inbound_ms\":0",
  )
  let step = planned(exe, fresh)
  assert_true(
    step
    is {
      "next": {
        "action": "deploy",
        "at": "tokyo",
        "command": "dockhand relay deploy 4002 --public 11.0.0.2 --to 11.0.0.3:6200 --dry-run",
        ..
      },
      ..
    },
    msg=step.stringify(),
  )
  let added = fresh
    .replace(old="absent", new="created")
    .replace(old="since_ms\":0", new="since_ms\":840000")
  assert_true(
    planned(exe, added)
    is { "next": { "action": "verify_inbound", "at": "tokyo", .. }, .. },
  )
  let partial = plan_input.replace(old="\"value\":200", new="\"value\":0")
  assert_true(
    planned(exe, partial)
    is { "next": { "action": "baseline", "from": ["b"], .. }, .. },
  )
}

///|
async test "jitter and stale history cannot displace a working entry" {
  let exe = binary()
  for
    trial in [
      plan_input.replace(old=":24}", new=":98}"),
      plan_input.replace(old=":22}", new=":96}").replace(old=":24}", new=":98}"),
      plan_input.replace(old="850000,\"rtt_ms\":22", new="600000,\"rtt_ms\":22"),
      plan_input.replace(old=":22}", new=":-1}"),
    ] {
    let report = planned(exe, trial)
    assert_true(
      report
      is {
        "preferred": "west",
        "keep": ["direct", "west", "tokyo", "derp"],
        ..
      },
      msg=report.stringify(),
    )
  }
  let stale = plan_input
    .replace_all(old="850000", new="550000")
    .replace_all(old="880000,\"rtt_ms", new="600000,\"rtt_ms")
  assert_true(
    planned(exe, stale)
    is { "preferred": Null, "next": { "action": "verify_inbound", .. }, .. },
  )
}

///|
async test "relay loss leaves direct and DERP available for system traffic" {
  let exe = binary()
  let outage = plan_input
    .replace_all(old="rex", new="system")
    .replace(old=":110}", new=":-1}")
    .replace(old=":115}", new=":-1}")
  assert_true(
    planned(exe, outage)
    is {
      "keep": ["direct", "tokyo", "derp"],
      "evaluation": [{ "lost": 2, "state": "down", .. }, ..],
      ..
    },
  )
  let both = outage
    .replace(old=":22}", new=":-1}")
    .replace(old=":24}", new=":-1}")
  assert_true(
    planned(exe, both)
    is {
      "preferred": Null,
      "keep": ["direct", "derp"],
      "next": { "action": "publish", "endpoints": [], .. },
      ..
    },
  )
}

///|
fn switched_input() -> String {
  plan_input
  .replace(old="\"published\":[]", new="\"published\":[\"tokyo\",\"west\"]")
  .replace(old="published_ms\":0", new="published_ms\":890000")
}

///|
async test "resume compares actual payload and VPN legs in each direction" {
  let exe = binary()
  // A loss after publication must not change the ranking used at publication.
  let later = switched_input().replace(
    old="\"rtt_ms\":24}",
    new="\"rtt_ms\":24},{\"at_ms\":895000,\"rtt_ms\":-1}",
  )
  guard @json.parse(later) is Object(data) &&
    data.get("samples") is Some(Array(samples)) else {
    fail("fixture")
  }
  async fn observe() {
    planned(exe, Json::object(data).stringify())
  }
  fn add(side, measure, path, start) {
    samples.push({
      "source": "a",
      "node": "rex",
      "a_port": 4100,
      "b_port": 5200,
      "id": 2,
      "side": Json::string(side),
      "measure": Json::string(measure),
      "path": Json::string(path),
      "value": 55,
      "start_ms": Json::number(start),
      "end_ms": 899000,
    })
  }
  add("a", "payload", "tokyo", 889999)
  add("a", "probe", "tokyo", 891000)
  assert_true(
    observe() is { "next": { "action": "retest", "from": ["a", "b"], .. }, .. },
  )
  add("a", "payload", "derp", 891000)
  add("a", "to_vpn", "unknown", 891000)
  let partial = observe()
  assert_true(
    partial is { "next": { "action": "retest", "from": ["b"], .. }, .. },
  )
  assert_false(partial.stringify().contains("DIRECT"))
  add("a", "from_vpn", "unknown", 891000)
  add("b", "payload", "direct", 891000)
  let full = observe()
  assert_true(
    full
    is {
      "advertised": ["tokyo", "west"],
      "evaluation": [_, { "name": "tokyo", "sent": 2, "lost": 0, .. }],
      "before": [{ "path": "west", .. }, { "path": "direct", .. }],
      "after": [
        { "path": "derp", "events": [{ "vpn": "detour", .. }], .. },
        { "path": "direct", .. },
      ],
      "next": { "action": "verified", .. },
      ..
    },
    msg=full.stringify(),
  )
  assert_true(full.stringify().contains("DIRECT"))
  assert_eq(observe(), full)
}

///|
async test "permission gaps and active Rex work prevent a disruptive plan" {
  rex_fixture((exe, root, env) => {
    apply_rex(exe, env, ["install"]) |> ignore
    @fs.write_text(root + "/work", "")
    for key in ["test_a", "test_b", "can_publish"] {
      let denied = plan_input.replace(old=key + "\":true", new=key + "\":false")
      assert_true(
        planned(exe, denied) is { "next": { "action": "blocked", .. }, .. },
      )
    }
    for state in ["busy", "unknown"] {
      let busy = switched_input().replace(old="none", new=state)
      assert_true(
        planned(exe, busy)
        is {
          "next": { "action": "wait", "command": "dockhand rex inspect", .. },
          ..
        },
      )
    }
    let idle = switched_input().replace(old="none", new="idle")
    let file = root + "/observations"
    @fs.write_text(file, idle)
    let before = invoke(exe, env, ["rex", "inspect"])
    let answer = invoke(exe, env, ["network", "plan", file])
    assert_eq(invoke(exe, env, ["rex", "inspect"]), before)
    guard answer is { "next": { "command": String(line), .. }, .. } else {
      fail(answer.stringify())
    }
    assert_eq(line, "dockhand rex restart --dry-run")
    let args = line.split(" ").drop(1).map(x => x.to_owned()).collect()
    assert_true(
      invoke(exe, env, args) is { "result": "waiting", "changed": False, .. },
    )
    assert_eq(@fs.read_text(root + "/writes"), "start\n")
    @fs.remove(root + "/work")
    assert_eq(field(apply_rex(exe, env, ["restart"]), "result"), "verified")
    let done = idle.replace(old="restarted_ms\":0", new="restarted_ms\":899000")
    assert_true(
      planned(exe, done)
      is { "next": { "action": "retest", "from": ["a", "b"], .. }, .. },
    )
  })
}

///|
async test "rollback restores publication before removing new listeners in reverse order" {
  let exe = binary()
  let changed = switched_input()
    .replace(old="none", new="idle")
    .replace(old="restarted_ms\":0", new="restarted_ms\":899000")
    .replace(old="failed\":false", new="failed\":true")
    .replace(old="existing\",\"since_ms\":2", new="created\",\"since_ms\":2")
  let restore = planned(exe, changed)
  assert_true(
    restore
    is {
      "next": { "action": "rollback", .. },
      "rollback": [
        { "action": "restore", "endpoints": ["11.0.0.1:4001"], .. },
        { "action": "restart", .. },
        { "action": "remove_created", "at": "tokyo", .. },
      ],
      ..
    },
    msg=restore.stringify(),
  )
  let both = changed
    .replace(old="existing", new="created")
    .replace(old="previous\":[\"west\"]", new="previous\":[]")
  assert_true(
    planned(exe, both)
    is { "rollback": [_, _, { "at": "tokyo", .. }, { "at": "west", .. }], .. },
  )
  let interrupted = both.replace(
    old="restarted_ms\":899000",
    new="restarted_ms\":0",
  )
  assert_true(
    planned(exe, interrupted)
    is {
      "rollback": [
        { "action": "restore", .. },
        { "at": "tokyo", .. },
        { "at": "west", .. },
      ],
      ..
    },
  )
}

///|
async test "a partial publication or late verification cannot pass as switched" {
  let exe = binary()
  for
    input in [
      switched_input().replace(old="[\"tokyo\",\"west\"]", new="[\"tokyo\"]"),
      switched_input().replace(
        old="inbound_ms\":880000",
        new="inbound_ms\":895000",
      ),
    ] {
    let report = planned(exe, input)
    assert_true(
      report is { "next": { "action": "rollback", .. }, .. },
      msg=report.stringify(),
    )
  }
}

///|
async test "path inputs reject foreign evidence and unsafe listener identities" {
  let exe = binary()
  for
    (old, new, code, fault) in [
      ("dockhand.paths", "wrong", 33, "unknown_kind"),
      ("version\":1", "version\":2", 34, "unknown_version"),
      ("rtt_ms\":22", "private\":true,\"rtt_ms\":22", 35, "unknown_field"),
      ("11.0.0.1:4001", "11.0.0.2:4002", 14, "bad_input"),
      ("11.0.0.1:4001", "11.0.0.1:4001 other", 14, "bad_input"),
      ("11.0.0.1:4001", "11.0.0.3:4001", 14, "bad_input"),
      ("850000", "890000", 14, "bad_input"),
      ("west", "missing", 14, "bad_input"),
      ("rex", "system", 14, "bad_input"),
      ("existing", "created", 14, "bad_input"),
      ("inbound_ms\":880000", "inbound_ms\":900001", 14, "bad_input"),
      ("path\":\"west", "path\":\"udp", 14, "bad_input"),
    ] {
    let bad = planned(exe, plan_input.replace(old~, new~), status=code)
    assert_eq(fault_code(bad), fault)
    assert_true(
      bad is { "faults": [{ "fix": String(fix), .. }], .. } &&
      fix.contains("dockhand help paths"),
    )
    assert_false(bad.stringify().contains("private"))
  }
}

///|
async test "a failed request after publication triggers rollback without touching existing services" {
  let exe = binary()
  let base = switched_input()
  let input = base.replace(
    old="\"samples\":[",
    new=(
      #|"samples":[{"source":"b","node":"rex","side":"b","a_port":4100,"b_port":5200,"id":2,"start_ms":891000,"end_ms":892000,"measure":"request","path":"unknown","value":-1},
    ),
  )
  assert_true(
    planned(exe, input)
    is {
      "next": { "action": "rollback", .. },
      "rollback": [{ "action": "restore", .. }],
      ..
    },
  )
  assert_true(
    planned(exe, plan_input.replace(old="existing", new="denied"))
    is { "next": { "action": "blocked", .. }, .. },
  )
  let unchanged = plan_input.replace(
    old="previous\":[\"west\"]",
    new="previous\":[\"tokyo\",\"west\"]",
  )
  assert_true(
    planned(exe, unchanged)
    is { "next": { "action": "retain", .. }, "rollback": [], .. },
  )
}
