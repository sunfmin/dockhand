///|
fn legacy_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "legacy",
    group="Run by the operator",
    text=(
      #|Run dockhand legacy as owner on the local or authenticated serving machine. This synchronous precheck reads known managers, versions and current SQLite intent without initializing a store. It contacts no gateway. Run once per account and separately on the relay.
      #|
      #|Example fields include {"retire":false,"versions":{"dockhand":"…","os":"…","rex":"…","tailscale":"…"},"renewers":{"rex":true,"tailscale":null},"relay_units":null,"intent":{"cursor":"1","scheduler_build":"…","rex":{"port":-1,"revision":"0"}},"legacy":[{"source":"…","duty":"…","command":"mapping import","requires":"…","verify":"…","gap":"…","rollback":"…","dockhand":"…","legacy_version":null,"acceptance":"pending","retire":false}]}.
      #|
      #|True means a known job or file exists. False covers just the checked names. Null means unavailable or inapplicable. Inspect other accounts, timers, boot loaders and custom jobs independently. For missing observations check Python 3.9+, manager access, platform and store version. Compare relay_units with relay ls. A scheduler build is stored intent. Check service status and the installed executable separately.
      #|
      #|## Retirement checklist
      #|
      #|Use Dockhand independently first. For rebuild follow dockhand help onboard. For takeover run doctor, ls, report and inspect before reviewing enroll for the complete local duties. Back up existing enrollment and verify it before changes. For UDP takeover follow dockhand mapping --help. Use the enrollment revision-checked undo or review restore. Recreate relay entries on separate ports, verify both directions before publishing and keep the previous route. Follow dockhand help operations for relay rollback and employee moves.
      #|
      #|Keep the legacy rows as evidence for the separate owners of mac-studio-setup and mac-host. Prefix command with dockhand and consult its command help for arguments. Record each deployed script revision or digest, observed binary versions, acceptance time, redacted result and recovery evidence privately per duty and machine. Null legacy_version requires independent verification. Empty commands are excluded. Leave Orca, unrelated launch jobs and personal tools alone.
      #|
      #|Rehearse switches in isolation. Preserve each original job and configuration. Stop on any gap. Defer migration acceptance until coverage is complete. Require successful real-machine verification and rollback evidence for each affected item before separate retirement review. Exit zero supplies a checklist. No result authorizes retirement.
    ),
  )
}
