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
