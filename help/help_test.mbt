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
