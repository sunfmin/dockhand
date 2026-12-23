///|
fn mac_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "mac",
    group="Run by the operator",
    text=(
      #|Prepare a Mac desktop for Hexnode or check and repair the local or serving Mac as owner. Each command returns one report. No SSH client, interactive prompt or stored login.
      #|
      #|## Before Dockhand
      #|
      #|On a machine with Dockhand run dockhand mac bootstrap desk | jq -er .script > setup.sh. The answer {"mac":"bootstrap","script":"…"} contains a standalone Bash script. Review it and use Hexnode Execute Custom Script with /bin/bash on that Mac. Use a trusted system PATH. Preview with --dry-run (default). Run with --apply as root after approval. Run one setup at a time. Each step reports status, fix when pending and repair when selected for a write. Repeat after each pending step.
      #|
      #|Deploy the approved open source tailscale CLI and tailscaled with its system LaunchDaemon through Hexnode. On a fresh Mac an administrator can run tailscaled install-system-daemon from a verified staging directory. Keep the desktop app off this host. Avoid reinstalling over a live daemon. No automatic download or daemon replacement. Keep console access, check network and SSH ACLs and drain existing sessions before changing Tailscale SSH. Enabling it takes over tailnet port 22. Complete login at the console. Never pass keys in the script. Install Dockhand, then continue as the intended agent user.
      #|
      #|## Read one app locally
      #|
      #|On the target Mac with a trusted PATH run dockhand mac permission ScreenCapture com.apple.screensharing.agent or dockhand mac permission PostEvent com.apple.screensharing.agent. Replace the bundle ID with the app to check. Put mac first without --server or --db. Choose one of {const:APP_SERVICES}. The bundle query for SystemPolicyAllFiles cannot verify the running daemon's signature.
      #|
      #|Example {"mac":"permission","bundle":"org.example.App","service":"Accessibility","source":"tccutil","status":"not_granted","resume":"dockhand mac permission Accessibility org.example.App"}. Status is granted, not_granted (including no record), limited or unavailable with a reason. Source sqlite covers only Screen Sharing on older systems. Unknown source means the interface could not be identified. Check Privacy & Security and run resume to read again. This never requests or resets permissions.
      #|
      #|## Installed Mac
      #|
      #|Run dockhand mac check desk. Expect {"mac":"check","name":"desk","host":"net-a/self","ready":false,"steps":[{"step":"login","status":"pending","fix":"…"}],"resume":"dockhand mac check desk"}. Follow each pending fix with the responsible person, then run resume on the same Mac and account. Check uses live local evidence without opening a local store. Host is the system node ID or null. Verify remote access independently. Local readiness cannot prove ACLs or interactive control. Use dockhand ls and enroll for duties. Use service install as the agent user in a GUI session. The scheduler starts at login, the system daemon at boot.
      #|
      #|Run dockhand mac profile | jq -er .mobileconfig > access.mobileconfig. Upload the generated SystemPolicyAllFiles profile in Hexnode and approve there. The answer {"mac":"profile","mobileconfig":"…"} requires the running system daemon and its valid designated requirement. Repeat after upgrades. Grant screen recording and input control separately in Sharing. An unreadable permission stays pending.
      #|
      #|For system repairs use an authorized root process with a trusted PATH. Run dockhand mac apply desk --dry-run for {"mac":"apply","name":"desk","changed":true,"undo":null,"irreversible":"…","steps":[…]}. Program gives the verified daemon path or an empty string. Each pass allows {const:SETUP_MS} ms for the system script. On job_failed the error names the pass, how it ended and its last words. System settings have no saved prior values. Review each repair before applying. Omit --dry-run for plan, plan_id, plan_expires and confirm. Run confirm with the same store and owner within ten minutes. On plan_changed review again. Recheck as the agent user. A failure may leave completed steps in place. Rerun to finish. No operation removes a firewall rule or stops a service.
    ),
    args=[
      @help.Arg::positional("verb", help="Mac operation.", values=[
        ("bootstrap", "Generate the preinstall script."),
        ("check", "Read whole-machine readiness."),
        ("apply", "Review or apply system repairs."),
        ("profile", "Generate a replacement MDM profile."),
      ]),
      @help.Arg::positional(
        "name",
        required=false,
        help="Required except for profile. Lowercase DNS label up to 63 characters.",
      ),
      @help.Arg::flag("dry-run", help="Preview apply without a plan or writes."),
      @help.Arg::option("confirm", help="Apply the reviewed plan ID."),
    ],
  )
}
