///|
priv struct Entry(String)

///|
impl @help.Command for Entry with fn help(self) {
  @help.CommandHelp::new(self.0, group="Tools", text="List hosts.")
}

///|
fn[T] faults(run : () -> T raise @help.Faults) -> Array[String] {
  try {
    ignore(run())
    []
  } catch {
    Faults(errors) => errors
  }
}

///|
test "unknown commands and topics name the available alternatives" {
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[
    Entry("list"),
  ]).topic(@help.Topic::new("setup", "Prepare a host."))
  let commands = faults(() => manual.command_help("missing"))
  assert_eq(commands, ["no command `missing`; commands are `list`"])
  let topics = faults(() => manual.topic_help("missing"))
  assert_eq(topics, ["no topic `missing`; topics are `setup`"])
}

///|
test "help links resolve by topic and the index summarizes only opening prose" {
  let manual = @help.Help::new("tool", text="See [setup](help:setup).", commands=[
    Entry("list"),
  ])
  let errors = faults(() => manual.index())
  assert_eq(errors, [
    "`tool`: the link `help:setup` names no topic; topics are none",
  ])
  let index = manual
    .topic(@help.Topic::new("setup", "Run `list? now` first! More details."))
    .topic(@help.Topic::new("notes", "## A heading.\nMore details."))
    .index()
  assert_true(
    index.contains(
      "- `tool help setup`: Run `list? now` first!\n- `tool help notes`\n",
    ),
  )
}

///|
priv struct Undocumented(String)

///|
impl @help.Table for Undocumented with fn code(self) {
  self.0
}

///|
impl @help.Table for Undocumented with fn help(_self) {
  " "
}

///|
test "manual validation reports missing code help and all topic faults together" {
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[
      Entry("list"),
    ])
    .table("refusals", [Undocumented("offline")])
    .topic(@help.Topic::new("all", "Read everything."))
    .topic(@help.Topic::new("setup", "Prepare a host."))
    .topic(@help.Topic::new("setup", "No opening sentence"))
  assert_eq(faults(() => @help.check(manual)), [
    "the code `offline` has no help", "a topic is named `all`, which `tool help all` answers with the whole manual",
    "two topics are named `setup`", "topic `setup` does not open with a sentence",
  ])
}

///|
test "a refused command line says every wrong value or the parser's reason, and whose help to read" {
  let choice = (name, values) => {
    @help.Arg::option(name, help="A choice.", values~)
  }
  let manual = @help.Help::new(
    "tool",
    text="Manage hosts.",
    commands=[Entry("list")],
    args=[
      choice("sort", [("name", "By name."), ("age", "By age.")]),
      choice("show", [("all", "Every host.")]),
    ],
  )
  fn refused(argv : Array[String]) -> String raise {
    guard manual.parse(argv) is Refused(why) else { fail("not refused") }
    why
  }

  assert_eq(
    refused(["list", "--sort", "size", "--show", "none"]),
    "`--sort` takes `name`, `age`, not `size`; `--show` takes `all`, not `none`; run `tool list --help`",
  )
  let unknown = refused(["list", "--nosuch"])
  assert_true(unknown.contains("--nosuch"), msg=unknown)
  assert_true(unknown.has_suffix("; run `tool list --help`"), msg=unknown)
  assert_false(unknown.has_prefix("error: "), msg=unknown)
  assert_true(refused(["nosuch"]).has_suffix("; run `tool --help`"))
}

///|
priv struct Page(@help.CommandHelp)

///|
impl @help.Command for Page with fn help(self) {
  self.0
}

///|
fn page(
  name : String,
  args~ : Array[@help.Arg] = [],
  stream~ : Bool = false,
  json~ : Bool = false,
) -> Page {
  Page(
    @help.CommandHelp::new(
      name,
      group="Tools",
      text="Do it.",
      args~,
      stream~,
      json~,
    ),
  )
}

///|
test "a hand-declared --json is refused, the tool's own or one command's" {
  let own = [@help.Arg::flag("json", help="Mine.")]
  let refused = "`--json` of `tool` is declared by hand: it is the help library's shared flag, so remove the declaration and read it with `Help::json`"
  let manual = (args, commands) => {
    @help.Help::new("tool", text="Manage hosts.", args~, commands~)
  }
  for
    by_hand in [
      manual(own, [page("list")]),
      manual([], [page("list", args=own), page("show")]),
    ] {
    assert_eq(faults(() => @help.check(by_hand)), [refused])
  }
  assert_eq(faults(() => @help.check(manual([], [page("list")]))), [])
}

///|
test "only a stream, a json command or --json is answered in JSON" {
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[
    page("list"),
    page("watch", stream=true),
    page("export", json=true),
  ])
  for
    line in [
      (["list"], false),
      (["list", "--json"], true),
      (["list", "--nosuch"], false),
      (["list", "--nosuch", "--json"], true),
      (["watch"], true),
      (["export"], true),
      (["export", "--nosuch"], true),
    ] {
    assert_eq(manual.json(line.0), line.1, msg=line.0.join(" "))
  }
}

///|
test "the whole manual lists the shared arguments once, a command's own page lists them too" {
  let shared = "Which hosts to read."
  let manual = @help.Help::new(
    "tool",
    text="Manage hosts.",
    args=[@help.Arg::option("hosts", help=shared)],
    commands=[page("list"), page("show")],
  )
  assert_eq(manual.manual().split(shared).count(), 2)
  assert_true(manual.command_help("list").contains(shared))
}

///|
test "a blank line of a field's text stays empty in words" {
  assert_eq(@help.words({ "note": "a\n\nb" }), "note:\n  a\n\n  b")
}
