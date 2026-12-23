///|
fn user_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "user",
    group="Run by the operator",
    text=(
      #|Manage standard Mac development accounts on the local or serving machine. Synchronous, owner only. Use one protected SQLite store as root with trusted system tools and Rex installed. Keep other directory provisioning paused. This assumes externally authenticated SSH and a matching access policy. No passwords, keys, admin membership or sudo rights are issued.
      #|
      #|Start with dockhand user add sample --dry-run. Use a new lowercase short name, 2 to 32 letters, digits, underscores or hyphens starting with a letter. The first unreserved block determines UID and DEV_PORT_BASE. A busy port or existing UID blocks creation. Choose another --port-base. Blocks coordinate assignments. Other processes can still bind ports.
      #|
      #|Writes preview {"user":"add","name":"sample","uid":600,"home":"/Users/sample","port_base":30000,"port_end":30099,"rex_socket":"/Users/sample/Library/Application Support/rex/server.sock","state":"absent","pending":"","revision":"0","busy":false,"changed":true,"target":"active","undo":null,"irreversible":"…"}. Omit --dry-run for plan, plan_id, plan_expires and confirm. Review the object and run the returned line on the same store with the same credential. Success adds before and reports the verified state. Identity is the directory UUID and home_id identifies the directory on disk. Repeat for changed false. Creation permanently reserves the name and UID.
      #|
      #|Run dockhand user inspect sample for the same identity, state, pending verb, revision, busy and cursor. Add and resume start Rex as the account with a clean environment. Use dockhand rex inspect as that user. The account holder handles any pairing separately.
      #|
      #|Have the holder close work, stop their Rex and log out before dockhand user suspend sample. Suspension blocks shell login and preserves data. Review the undo line to resume. To retire, run dockhand user remove sample --keep-home after suspension. This deletes only the directory record and retains the original home under root ownership. There is no purge or identity undo. Review external access separately.
      #|
      #|Allow {const:SETUP_MS} ms per account script pass. On job_failed check for slow directory lookups, a conflicting identity, privileges or work. Resolve the cause and review the pending verb again after interruption. On plan_changed review a fresh plan.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Account operation.",
        values=@core.user_verbs.iter().collect(),
      ),
      @help.Arg::positional("name", help="Exact local account name."),
      @help.Arg::option(
        "port-base",
        help="Add only. First of 100 ports, a multiple of 100 from 30000 to 49000.",
      ),
      @help.Arg::flag(
        "keep-home",
        help="Required only for remove. Preserve data in place.",
      ),
      @help.Arg::option("confirm", help="One-use plan ID."),
      @help.Arg::flag("dry-run", help="Preview a write without applying it."),
    ],
  )
}
