///|
priv struct Host(@help.Arg)

///|
impl @help.Command for Host with fn help(self) {
  @help.CommandHelp::new("host", group="Tools", text="Manage hosts.", args=[
    @help.Arg::positional("verb", help="Action.", values=[
      (
        "add", "Add a host to the list of machines that accept builds for this team.",
      ),
      ("list", "List hosts."),
    ]),
    @help.Arg::flag("dry-run", help="Preview changes.", field=Switch),
    self.0,
  ])
}

///|
fn host_manual(key~ : String = "name") -> @help.Help[Host] {
  let name = @help.Arg::option("name", help="Host name.", field=Text, key~, verbs=[
    "add",
  ])
  @help.Help::new("tool", text="Manage hosts.", commands=[Host(name)])
}

///|
test "verb requests include common fields and only the selected verb's fields" {
  let manual = host_manual()
  @help.check(manual)
  guard manual.parse(["host", "add", "--name", "mars", "--dry-run"])
    is Run(cmd, args) else {
    fail("host add was refused")
  }
  assert_eq(
    manual.request(cmd, args),
    Ok({ "command": "host", "verb": "add", "dry_run": true, "name": "mars" }),
  )
  guard manual.parse(["host", "list"]) is Run(cmd, args) else {
    fail("host list was refused")
  }
  assert_eq(
    manual.request(cmd, args),
    Ok({ "command": "host", "verb": "list", "dry_run": false }),
  )
}

///|
test "a verb field cannot reuse a common request key" {
  assert_eq(faults(() => @help.check(host_manual(key="dry_run"))), [
    "`--name <name>` of `tool host`: a second field `dry_run`",
  ])
}

///|
test "request generation groups fields by verb and wraps verb help at 80 columns" {
  let source = host_manual().request_source(rewrite="generate")
  assert_true(source.contains("  Host(HostVerb, dry_run~ : Bool)\n"))
  assert_true(source.contains("#derive(Eq, Debug)\npub(all) enum HostVerb {\n"))
  let add =
    #|  /// `host add`: Add a host to the list of machines that accept builds for this
    #|  /// team.
    #|  Add(name~ : String)
  assert_true(source.contains(add))
}

///|
test "a command without verbs gets a request variant and no verb enum" {
  let plain = @help.Help::new("tool", text="Manage hosts.", commands=[
    Entry("status"),
  ])
  let status = plain.request_source(rewrite="generate")
  assert_true(status.contains("  Status\n"))
  assert_false(status.contains("StatusVerb"))
  // The enum closes once: no verb enum's brace follows it.
  assert_true(status.contains("  Status\n}\n\n///|\n/// The request as JSON"))
}

///|
impl @json.FromJson for Entry with fn from_json(json, path) {
  let fields = @help.Fields::new(json, path)
  let entry = Entry(fields.command())
  fields.end()
  entry
}

///|
test "request decoding rejects unread keys and accepts the command it read" {
  let entry : Entry = @json.from_json({ "command": "status" })
  assert_eq(entry.0, "status")
  let refusal = try {
    let _ : Entry = @json.from_json({ "command": "status", "extra": true })
    None
  } catch {
    JsonDecodeError((_, why)) => Some(why)
  }
  assert_eq(refusal, Some("the request has a key it does not take: `extra`"))
}

///|
priv struct Spec(@help.CommandHelp)

///|
impl @help.Command for Spec with fn help(self) {
  self.0
}

///|
#derive(Eq, Debug)
priv struct Decoded {
  command : String
  verb : String?
  port : Int32
  retries : Int32
  note : String?
}

///|
impl @json.FromJson for Decoded with fn from_json(json, path) {
  let fields = @help.Fields::new(json, path)
  let command = fields.command()
  let verb = fields.verb()
  if command != "sync" {
    raise fields.unknown(command, verb)
  }
  let port : Int32 = fields.need("port")
  let retries : Int32 = fields.or("retries", 3)
  let note : String? = fields.optional("note")
  fields.end()
  { command, verb, port, retries, note, }
}

///|
fn decode_error(json : Json) -> String? {
  try {
    let _ : Decoded = @json.from_json(json)
    None
  } catch {
    JsonDecodeError((_, why)) => Some(why)
  }
}

///|
test "Fields decodes verb, required, defaulted and optional fields and reports bad shapes" {
  let full : Decoded = @json.from_json({
    "command": "sync",
    "verb": "push",
    "port": 443,
    "retries": 5,
    "note": "ok",
  })
  assert_eq(full, {
    command: "sync",
    verb: Some("push"),
    port: 443,
    retries: 5,
    note: Some("ok"),
  })
  let minimal : Decoded = @json.from_json({
    "command": "sync",
    "port": 80,
    "note": Json::null(),
  })
  assert_eq(minimal, {
    command: "sync",
    verb: None,
    port: 80,
    retries: 3,
    note: None,
  })
  assert_eq(
    decode_error(Json::array([])),
    Some("a request is an object naming its `command`"),
  )
  assert_eq(
    decode_error({}),
    Some("a request is an object naming its `command`"),
  )
  assert_eq(
    decode_error({ "command": "sync", "verb": 1 }),
    Some("a request's `verb` is a string"),
  )
  assert_eq(
    decode_error({ "command": "sync" }),
    Some("the request names no `port`"),
  )
  assert_eq(
    decode_error({ "command": "other", "verb": "run" }),
    Some("no command `other run`"),
  )
  assert_eq(decode_error({ "command": "other" }), Some("no command `other`"))
  assert_eq(@help.nullable(Some(4)), Json::number(4.0))
  assert_eq(@help.nullable((None : Int32?)), Json::null())
}

///|
test "request parsing converts whole, optional, list and default arguments and refuses bad values" {
  let cmd = Spec(
    @help.CommandHelp::new("run", group="Tools", text="Run a check.", args=[
      @help.Arg::positional(
        "target",
        help="Target host.",
        required=false,
        field=Text,
      ),
      @help.Arg::option("port", help="Port.", default="80", field=Whole),
      @help.Arg::option("limit", help="Max items.", field=Whole),
      @help.Arg::option("tag", help="Label.", field=Optional(Text)),
      @help.Arg::option(
        "code",
        help="Accepted code.",
        repeatable=true,
        field=List(Whole),
      ),
    ]),
  )
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[cmd])
  @help.check(manual)
  guard manual.parse([
      "run", "alpha", "--limit", "5", "--code", "200", "--code", "204",
    ])
    is Run(parsed, args) else {
    fail("valid run command was refused")
  }
  assert_eq(
    manual.request(parsed, args),
    Ok({
      "command": "run",
      "target": "alpha",
      "port": 80,
      "limit": 5,
      "tag": Json::null(),
      "code": [200, 204],
    }),
  )
  guard manual.parse(["run", "alpha", "--limit", "5", "--tag", "canary"])
    is Run(parsed, args) else {
    fail("optional tag was refused")
  }
  assert_eq(
    manual.request(parsed, args),
    Ok({
      "command": "run",
      "target": "alpha",
      "port": 80,
      "limit": 5,
      "tag": "canary",
      "code": [],
    }),
  )
  guard manual.parse(["run", "--limit", "5"]) is Run(parsed, args) else {
    fail("missing positional failed in argparse")
  }
  assert_eq(manual.request(parsed, args), Err("`tool run` takes `<target>`"))
  guard manual.parse(["run", "alpha"]) is Run(parsed, args) else {
    fail("missing required option failed in argparse")
  }
  assert_eq(
    manual.request(parsed, args),
    Err("`tool run` takes `--limit <limit>`"),
  )
  guard manual.parse(["run", "alpha", "--limit", "bad"]) is Run(parsed, args) else {
    fail("non-integer option failed in argparse")
  }
  assert_eq(
    manual.request(parsed, args),
    Err("`--limit` is a whole number, not `bad`"),
  )
  guard manual.parse(["run", "alpha", "--limit", "5", "--code", "oops"])
    is Run(parsed, args) else {
    fail("non-integer list element failed in argparse")
  }
  assert_eq(
    manual.request(parsed, args),
    Err("`--code` is a whole number, not `oops`"),
  )
}

///|
test "request generation emits typed fields, defaults and verb-only commands" {
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[
    Spec(
      @help.CommandHelp::new("deploy", group="Tools", text="Deploy a build.", args=[
        @help.Arg::positional("verb", help="Action.", values=[
          ("start", "Start a deployment."),
        ]),
        @help.Arg::option("port", help="Port.", default="8080", field=Whole, verbs=[
          "start",
        ]),
        @help.Arg::option("mode", help="Mode.", default="fast", field=Text, verbs=[
          "start",
        ]),
        @help.Arg::option("role", help="Role.", field=Code("Role"), verbs=[
          "start",
        ]),
        @help.Arg::option("note", help="Note.", field=Optional(Text), verbs=[
          "start",
        ]),
        @help.Arg::option(
          "code",
          help="Codes.",
          repeatable=true,
          field=List(Whole),
          verbs=["start"],
        ),
      ]),
    ),
  ])
  @help.check(manual)
  let source = manual.request_source(rewrite="generate")
  assert_true(source.contains("  Deploy(DeployVerb)\n"))
  assert_true(
    source.contains(
      "  Start(port~ : Int32, mode~ : String, role~ : Role, note~ : String?, code~ : Array[Int32])\n",
    ),
  )
  assert_true(source.contains("fields.or(\"port\", 8080)"))
  assert_true(source.contains("fields.or(\"mode\", \"fast\")"))
  assert_true(source.contains("fields.optional(\"note\")"))
  assert_true(source.contains("@help.nullable(note)"))
}

///|
test "manual validation reports every invalid field declaration" {
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[
    Spec(
      @help.CommandHelp::new(
        "local",
        group="Tools",
        text="Run locally.",
        request=false,
        args=[@help.Arg::option("x", help="Option.", field=Text)],
      ),
    ),
    Spec(
      @help.CommandHelp::new("bad", group="Tools", text="Bad command.", args=[
        @help.Arg::positional("verb", help="Action.", values=[("go", "Go now.")]),
        @help.Arg::flag("flag-text", help="Bad flag.", field=Text),
        @help.Arg::option("opt-switch", help="Bad option.", field=Switch),
        @help.Arg::option("non-repeat", help="Bad list.", field=List(Text)),
        @help.Arg::option(
          "reserved",
          help="Reserved key.",
          key="command",
          field=Text,
        ),
        @help.Arg::option("orphan", help="Unknown verb.", field=Text, verbs=[
          "missing",
        ]),
      ]),
    ),
  ])
  assert_eq(faults(() => @help.check(manual)), [
    "`--x <x>` of `tool local` declares a field, and the command is no request",
    "`--flag-text` of `tool bad`: a flag's field, and only a flag's, is `Switch`",
    "`--opt-switch <opt-switch>` of `tool bad`: a flag's field, and only a flag's, is `Switch`",
    "`--non-repeat <non-repeat>` of `tool bad`: a `List` field is a repeatable option's",
    "`--reserved <reserved>` of `tool bad`: its key `command` is the request's tag",
    "`--orphan <orphan>` of `tool bad`: no verb `missing`; its verbs are `go`",
  ])
}
