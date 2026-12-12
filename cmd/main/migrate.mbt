///|
fn migrate_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "migrate",
    group="Run by the operator",
    text=(
      #|Move a reviewed home between Macs. Owner only, synchronous on the local or serving machine. Read dockhand user --help for prerequisites. Use a protected root store and trusted Python 3.9+, ioreg, who, lsof, optokens and Rex on each Mac. Put the same fresh Fernet key in DOCKHAND_MIGRATION_KEY in each dockhand optokens profile. Use an absolute --db and keep its directory private. Reserve DB.BATCH.home and its .partial sibling for Dockhand.
      #|
      #|1. Pause edits and review the portable set with the holder. Include Documents, Desktop, Projects, Work, Pictures, Music, Movies, Downloads and .editorconfig. Hidden files are skipped except .editorconfig, .gitignore and .gitattributes. Skip Library, Rex, Tailscale, dependency trees and recognized key, credential and device files. Links, sockets, special files, other owners, nested volumes and detected secrets can block export. Remove sensitive material from the set first. Filters cannot recognize arbitrary or embedded secrets. Keep a separate backup.
      #|
      #|2. On the source run dockhand migrate export sample --batch move1 --dry-run. For each write, omit --dry-run for plan, plan_id, plan_expires and confirm. Review and run the returned line with the same owner and store. Repeat for changed false. Use a new batch for changed source data. Export writes an encrypted snapshot and cannot recall copies.
      #|
      #|3. Run dockhand migrate handoff sample --batch move1 for artifact, sha256, snapshot, files, bytes, selection, pins and cursor. Copy the encrypted artifact yourself to the resolved destination database path plus .move1.home with mode 0600. Check sha256 independently. Keep the artifact immutable through acceptance. No transfer or remote shell runs here.
      #|
      #|4. On the destination review dockhand migrate prepare sample --batch move1 --sha256 DIGEST. Replace DIGEST with the handoff checksum. This permanently reserves a fresh standard account, opens login for reauthorization and starts local Rex. Resolve name, operator or port conflicts first. Use a different local --port-base if needed. Restrict external access to the holder.
      #|
      #|5. Review dockhand migrate import sample --batch move1. Maps ownership to the new UID, directories and owner executables to 0700, other files to 0600. No ACLs, extended attributes, tool binaries, login state or service identities travel from the managed environment. Files are retained. On job_failed check space and conflicts. Repair and review again to resume matching files. Imported data is never overwritten.
      #|
      #|6. Run dockhand migrate compare sample --batch move1 for home_matches and templates_match. Match selection and pins using dockhand dev catalog and the returned apply line with locally approved sources. The holder must authorize tools, any proxy and networked Rex afresh. Issue any local grants separately. Keep an interactive session visible to who. Run dockhand migrate verify sample --batch move1 for login and rex verified. Check the login shell, local tool versions, Rex socket owner and HTTPS readiness on failure.
      #|
      #|7. Review dockhand migrate switch sample --batch move1 to repeat verification and enable eligible environment grants. Direct callers to that machine. The source stays active. To undo, return callers to the source, have the holder drain destination work including Rex and log out, then review dockhand migrate withdraw sample --batch move1. This suspends destination login even without the artifact. Resume, reauthorize and switch again to return. Neither home is deleted. Deletion requires separate authorization.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="One migration step.",
        values=@core.migration_verbs.iter().collect(),
      ),
      @help.Arg::positional("name", help="Exact standard account name."),
      @help.Arg::option(
        "batch",
        help="Same ID on both Macs. Up to 48 lowercase letters, digits or hyphens. Start with a letter or digit.",
      ),
      @help.Arg::option(
        "sha256",
        help="Prepare only. Expected encrypted file digest.",
      ),
      @help.Arg::option("port-base", help="Prepare only. New local port block."),
      @help.Arg::option("confirm", help="One-use plan ID."),
      @help.Arg::flag("dry-run", help="Preview a write."),
    ],
  )
}
