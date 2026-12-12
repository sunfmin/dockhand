///|
fn proxy_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "proxy",
    group="Run by the account holder",
    text=(
      #|Run dockhand proxy setup as the standard Mac account holder. Use dockhand proxy start, status, restart, update or stop locally.
    ),
  )
}
