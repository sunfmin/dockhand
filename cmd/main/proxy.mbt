///|
fn proxy_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "proxy",
    group="Run by the account holder",
    text=(
      #|Manage your personal mihomo on this Mac. Use your standard account without sudo. Put proxy first, without --server or --db.
      #|
      #|Ask the owner to activate a standalone mihomo pin with dev apply. Requires /usr/bin/python3 3.9+, system Ruby for YAML, curl, launchctl, lsof and optokens in a system or Homebrew bin directory. Use a private optokens vault. Run optokens put dockhand --fields MIHOMO_SUBSCRIPTION and enter your HTTPS URL on the one-time page. Keep secrets out of arguments and names.
      #|
      #|Run dockhand proxy legacy first. With no prior manager run dockhand proxy setup then dockhand proxy start. The user LaunchAgent runs across SSH disconnects and loads at login. Use proxy status, restart or stop. Stop removes automatic startup until start. A repeated setup preserves the existing configuration. Run proxy update to read optokens and the active pin again. Sync your optokens copy first after remote changes. Keep the old selection available in the subscription.
      #|
      #|Setup imports inline Clash nodes and flattens nested groups to selectable nodes. Use HTTP, SOCKS5, SS, Trojan, VMess or VLESS with basic TCP or WebSocket fields. Providers, custom rules, plug-ins, extra listeners, TUN and system routes are excluded. Keep the home and ~/.dockhand/proxy private. The HTTP and control ports are DEV_PORT_BASE plus 98 and 99.
      #|
      #|## Run tools
      #|
      #|Try dockhand proxy run -- git clone https://github.com/example/project.git or use run -- brew update, run -- npm view npm, run -- uv sync, run -- pixi install, run -- mise install, run -- codex or run -- claude. Run requests a proxy even with a direct policy. It checks authentication before executing the tool and passes through its streams, arguments, signals and exit code.
      #|
      #|Use dockhand proxy policy set codex proxy then dockhand proxy exec -- codex. Inspect with proxy policy show codex, switch with proxy policy set codex direct or remove with proxy policy clear codex. Exec defaults to direct and clears inherited proxy variables. Example result {"tool":"codex","policy":null,"effective":"direct"}. For one private install put dockhand proxy run -- before the entire dockhand tools install command. Use its explicit transfer approval. This nested invocation has no policy. Only these Dockhand launches use policy. No shell, system, Rex or Tailscale settings change.
      #|
      #|Use trusted clients and descendants that honor HTTP_PROXY, HTTPS_PROXY and NO_PROXY. They inherit private credentials. Disable environment tracing and conflicting client proxy settings. Verify the installed version and actual path before relying on it. SSH, clients ignoring these variables and client-specific overrides cannot be forced. Local and tailnet addresses have bypass rules.
      #|
      #|## Inspect and choose
      #|
      #|Status reports service and pin without downloads. Root can only use proxy status --all for accounts and listener health. Run proxy check for service, controller, authentication and github HTTPS reachability. A null github means the request was skipped.
      #|
      #|Run dockhand proxy select to list groups and nodes, proxy select NAME or proxy select --region jp. Put --group GROUP after select to work in another group. Use public display names. Proxy optimize previews the cost. Proxy optimize --apply changes routes during testing. It samples Claude and GitHub in sequence for the current node and, if slow, up to six alternatives. Allow up to 64 MiB of samples plus metadata and redirects. A fast node delivers at least 1024 KiB/s on both. The result includes node, group, claude_kib, github_kib and fast. Restart after an interrupted trial.
      #|
      #|When downloads slow down run dockhand proxy check first. If stopped run proxy start. For a new subscription or pin use proxy update, check again and review proxy optimize before --apply. Avoid active transfers during a switch. A failed proxy request stops the command. Do not retry direct without authorization.
      #|
      #|For a fresh setup without takeover run dockhand proxy stop, then proxy remove --dry-run and proxy remove --confirm. This erases the stopped slot including its local node credentials. Expect changed true then false on repetition. Check proxy status for unconfigured. Use proxy recover to finish an interrupted removal. The optokens entry, tool selection and policy remain. Use setup to start over.
      #|
      #|## Handoff
      #|
      #|Proxy legacy reports installed, loaded, parked and pending. Pause all outside reloaders first. Rehearse with dockhand proxy takeover --dry-run, then run dockhand proxy takeover --confirm yourself. It parks the original orca-studio.mihomo plist, preserves ~/mihomo and starts the new manager. Verify proxy check, bypass and real downloads in isolation. Use proxy rollback to hand back. Keep the original script until separate acceptance.
      #|
      #|On proxy_unavailable (exit 1) follow fix. Check identity, launchd and both listener owners. Never terminate an unknown job. After interruption run proxy status then proxy recover for a pending operation. This restores the prior state or completes handback.
    ),
  )
}
