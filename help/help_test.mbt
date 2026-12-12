///|
priv struct Entry(String)

///|
impl @help.Command for Entry with fn help(self) {
  @help.CommandHelp::new(self.0, group="Tools", text="List hosts.")
}

///|
test "unknown commands and topics name the available alternatives" {
  let manual = @help.Help::new("tool", text="Manage hosts.", commands=[
    Entry("list"),
  ]).topic(@help.Topic::new("setup", "Prepare a host."))
  let commands = try {
    ignore(manual.command_help("missing"))
    []
  } catch {
    Faults(errors) => errors
  }
  assert_eq(commands, ["no command `missing`; commands are `list`"])
  let topics = try {
    ignore(manual.topic_help("missing"))
    []
  } catch {
    Faults(errors) => errors
  }
  assert_eq(topics, ["no topic `missing`; topics are `setup`"])
}

///|
test "help links resolve by topic and the index summarizes only opening prose" {
  let manual = @help.Help::new("tool", text="See [setup](help:setup).", commands=[
    Entry("list"),
  ])
  let errors = try {
    ignore(manual.index())
    []
  } catch {
    Faults(errors) => errors
  }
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
