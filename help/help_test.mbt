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
