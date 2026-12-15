///|
fn dev_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "dev",
    group="Run by the operator",
    text=(
      #|Compose versioned tools on the local or serving Mac. Owner only, synchronous. Start with dockhand dev catalog. For self-service installs, private Homebrew and PATH see dockhand tools --help.
      #|
      #|Use the protected root store from dockhand user --help and an active standard account. Requires Python 3.9 or later and curl on the system path. Catalog returns templates mapped to tool pins, packages mapped to approved archives and cursor. The six initial selections have no trusted downloads until you register sources.
      #|
      #|## Prepare
      #|
      #|Try dockhand dev define web@2 --pin jq@1.7.1 --pin node@22.14.0 --dry-run. Use base, agent, web, go, rust or moonbit and a numeric revision. Use exact dotted numeric versions of jq, git, rg, codex, node, npm, go, rustc, cargo, moon or mihomo. Supply trusted relocatable tar.gz packages built for this Mac with executable bin/TOOL, dependencies included, regular files and directories without links. Check the digest and compressed length independently.
      #|
      #|Run dockhand dev source jq@1.7.1 --sha256 HEX --bytes LENGTH --dry-run. Have the holder place the archive at ~/.dockhand/cache/HEX.tar.gz or add --url https://example.invalid/jq.tar.gz with the approved public file URL and --cents for estimated transfer charges. Use a direct HTTPS response without login, redirects, query or secrets. No purchasing. Each catalog addition returns dev, name, spec and changed. Revisions and package pins are immutable. A new entry has undo null and irreversible.
      #|
      #|## Install and check
      #|
      #|Run dockhand dev apply sample --template base@1 --template web@2 --dry-run. This replaces the selection. Duplicate pins share one installation. Resolve conflicts by defining compatible revisions. Add --download BYTES to allow missing transfers. For a personal HTTP proxy add --proxy on this application. See dockhand proxy --help. As the holder UID, check the managed listener and authentication at DEV_PORT_BASE plus 98. Without managed state a holder-owned HTTP listener at the same loopback address remains supported. A failed proxy download stops that step. Review again without --proxy for direct access. No global settings, startup files or existing proxies change.
      #|
      #|For any write omit --dry-run to receive plan, plan_id, plan_expires and confirm when a change is needed. Review and run confirm on the same store as the same owner. On plan_changed review again. The holder can add $HOME/.dockhand/current/bin to PATH for the current shell. The undo line reviews the former selection. Use --template none to deactivate. Download charges, package copies and audit history remain.
      #|
      #|Run dockhand dev inspect sample for live evidence and cursor. Example fields include {"dev":"inspect","name":"sample","uid":600,"account_revision":"2","revision":"2","desired":{"templates":["base@1"],"proxy":false},"active":{"templates":["base@1"],"proxy":false},"permission":"standard","proxy_port":0,"changed":false,"plan":{"state":"active","proxy":"off","writable":true,"download_bytes":"0","estimated_cents":0,"blocked":"","tools":[{"package":{"pin":"jq@1.7.1","bytes":900,"sha256":"…","url":"","cents":0},"status":{"pin":"jq@1.7.1","step":"ready","observed":"1.7.1","cached":false,"login":"none"},"next":"ready"}]},"last":{"state":"active","proxy":"off","writable":true,"rows":[…]},"handoff":"…","cursor":"…"}. Apply gives the reviewed plan and resulting active selection and last observation. Cached means a verified archive was used. Active records the last successful selection. Inspect probes desired tools again with zero download allowance. On login handoff have the holder run codex login privately. Manage keys and subscriptions through optokens.
      #|
      #|On job_failed check last and plan.tools. Register a missing source, supply the cache or raise the download budget. For proxy or download errors check connectivity. For checksum, unpack or version errors verify the archive and use a new pin if needed. For occupied, permission or runner_failed inspect the account, Python and private directory. A null last with pending work indicates interruption. Repeat apply after repair. Ready tools stay available for retry. Activation waits for the complete selection.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Development operation.",
        values=@core.dev_verbs.iter().collect(),
      ),
      @help.Arg::positional(
        "name",
        help="Template revision, package pin or account.",
        required=false,
      ),
      @help.Arg::option(
        "pin",
        help="Exact tool@version for define. Repeat for more tools.",
        repeatable=true,
      ),
      @help.Arg::option(
        "template",
        help="Exact template@revision for apply. Repeat to combine.",
        repeatable=true,
      ),
      @help.Arg::option("sha256", help="Approved lowercase archive digest."),
      @help.Arg::option("bytes", help="Exact compressed archive length."),
      @help.Arg::option(
        "url",
        help="Public HTTPS archive. Omit for cache only.",
      ),
      @help.Arg::option(
        "cents",
        help="Estimated US cents per download, default zero.",
      ),
      @help.Arg::option(
        "download",
        help="Allow at most this many compressed bytes. Default offline.",
      ),
      @help.Arg::flag(
        "proxy",
        help="Require the account's loopback proxy for downloads.",
      ),
      @help.Arg::option("confirm", help="One-use plan ID."),
      @help.Arg::flag("dry-run", help="Preview a write without applying it."),
    ],
  )
}
