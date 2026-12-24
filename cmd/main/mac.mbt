///|
fn mac_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "mac",
    group="Run by the operator",
    text=(
      #|Check your desktop, System Settings or TCC permissions on this Mac, or prepare and repair a Mac as owner. Never auto-approves privacy permissions, clicks consent prompts or modifies TCC.db. Each command returns one report. No SSH client, interactive prompt or stored login.
      #|
      #|## Scope and subcommands
      #|
      #|Holder-local commands (put mac first, no --server, --db, store, sudo or HTTP): `dockhand mac desktop status` (read-only GUI login, console, lock, Screen Sharing/RFB banner, MDM and Peekaboo evidence); `dockhand mac permission SERVICE TARGET` and `dockhand mac settings handoff SERVICE TARGET` (read-only TCC/path status via tccutil list or read-only SQLite for exact ScreenCapture paths; never requests, resets or approves grants); `dockhand mac settings open PAGE` (asks macOS open to show a System Settings pane; sharing and privacy panes stay manual-only); `dockhand mac settings view dock` and `set dock animate on|off SNAPSHOT` (the only automated Accessibility `AXPress` UI control in Dockhand, limited to the Desktop & Dock animation switch); and `dockhand mac settings diagnose "$EXE" "$SHA256"` (verifies the signed boltdisplay SHA-256 and runs `"$EXE" diagnose` as the caller and in a temporary gui/UID launchd job to compare effective screenRecording access; never grants consent).
      #|
      #|Owner setup and MDM commands (`bootstrap`, `check`, `apply`, `profile`): the root setup script's `screen` step runs `launchctl enable system/com.apple.screensharing` and `launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist` (alongside hostname, updates, pmset, tailscaled LaunchDaemon and firewall app allow), without granting per-user Screen Sharing access or any privacy/TCC permissions. `dockhand mac profile` generates a `.mobileconfig` MDM profile only for tailscaled's `SystemPolicyAllFiles` (Full Disk Access), never Screen Recording (`ScreenCapture`) or Accessibility.
      #|
      #|Remote Screen Sharing and lock-screen entry belong to `dockhand here screen` on the viewing Mac (see `dockhand here --help`): `--login-once` connects over verified SSH/ARD via headless noVNC/Playwright and stays view-only (`--hold`); `--unlock-once` types the verified password once into the verified macOS lock screen only, then returns to view-only mode—never clicking UI buttons, dragging apps or approving Screen Recording/TCC dialogs.
      #|
      #|## Before Dockhand
      #|
      #|On a machine with Dockhand run dockhand mac bootstrap desk | jq -er .script > setup.sh. The answer {"mac":"bootstrap","script":"…"} contains a standalone Bash script checking and repairing admin, name, updates, power, boot, login, ssh, allow, firewall and screen (which enables and bootstraps `system/com.apple.screensharing` via `launchctl` without changing per-user Sharing access or TCC grants). Review it and use Hexnode Execute Custom Script with /bin/bash on that Mac. Use a trusted system PATH. Preview with --dry-run (default). Run with --apply as root after approval. Run one setup at a time. Each step reports status, fix when pending and repair when selected for a write. Repeat after each pending step.
      #|
      #|Deploy the approved open source tailscale CLI and tailscaled with its system LaunchDaemon through Hexnode. On a fresh Mac an administrator can run tailscaled install-system-daemon from a verified staging directory. Keep the desktop app off this host. Avoid reinstalling over a live daemon. No automatic download or daemon replacement. Keep console access, check network and SSH ACLs and drain existing sessions before changing Tailscale SSH. Enabling it takes over tailnet port 22. Complete login at the console. Never pass keys in the script. Install Dockhand, then continue as the intended agent user.
      #|
      #|## Desktop over SSH
      #|
      #|Run dockhand mac desktop status on the target Mac as the account holder with /usr/bin/python3 3.9+ and trusted tools on PATH. Put mac first without --server or --db for both desktop and permission. These local reads use no store, sudo or HTTP. They never capture the screen, open an app or send input.
      #|
      #|Example {"mac":"desktop","status":"observed","gui":"present","console":"self","lock":"unknown","here":{"desktop":false,"ssh":true,"rex":false},"sharing":"not_running","rfb":"RFB 003.889","mdm":"enrolled","permissions":{"recording":"granted","control":"not_granted"},"peekaboo":{"source":"local","recording":"granted","accessibility":"unknown"},"next":["…"],"resume":"dockhand mac desktop status"}. Unsupported platform or unavailable holder gives status unsupported or unavailable with fix. Read status even on exit 0.
      #|
      #|GUI is your launchd login domain (present, absent, unknown). Console is self, other, empty or unknown. Lock is locked, unlocked or unknown for your own console. Only here.desktop concerns local foreground delivery. See dockhand here --help. At the login window sign in as yourself. FileVault preboot may require someone authorized at the Mac to unlock the disk before SSH works.
      #|
      #|Sharing is running, not_running, loaded, absent or unknown before the loopback check. Launchd may start on demand. RFB reads the banner on 127.0.0.1 port 5900 for up to one second, sending nothing. A timeout, refused, invalid or unavailable result needs a local recheck. Even a banner leaves remote reachability, login, viewing and control unverified. Check MDM enrollment and Sharing access with the administrator, follow next and run resume.
      #|
      #|Permissions cover Screen Sharing only. Optional peekaboo bridge status --json and peekaboo permissions status --json report separate evidence. Source local means the local tool was selected. Missing permissions are unknown. Check the intended Bridge separately.
      #|
      #|## System Settings from SSH
      #|
      #|On the verified target as yourself run dockhand mac settings open sharing. Put mac first without --server or --db. Requires your own home, /usr/bin/python3 and a unique completed console login with gui/UID. This is separate from here.desktop. Example {"mac":"settings","page":"sharing","status":"requested","lock":"locked","next":"…"}. Requested means open accepted the request. Verify the visible page yourself. Even a locked session can receive the request without Peekaboo. No login, unlock or permission change is performed. On unavailable or unsupported follow fix and retry dockhand mac desktop status.
      #|
      #|On the viewing Mac see dockhand here --help for direct or Tailhopper routes. For a verified direct host, run dockhand here screen studio.local --direct --probe with its name. From a foreground terminal on that Mac replace --probe with --local to open Screen Sharing. You can also use New Connection in Apple Screen Sharing. Match the host to your SSH destination and choose Standard. Sign in as the same registered user, verify the desktop and unlock it yourself. Stop on another user or an unexpected prompt. If unavailable, arrange local login and ask the administrator to check allowed users. Keep passwords and Touch ID in the native UI.
      #|
      #|Choose open with sharing, dock, screen-recording, remote-desktop, accessibility (app control), automation or full-disk-access. Check the page title, especially on older systems. Sharing and privacy pages are for manual operation only.
      #|
      #|## Review and restore a Dock setting
      #|
      #|Run dockhand mac settings open dock. Keep one Desktop & Dock window frontmost and Animate opening applications visible. Run dockhand mac settings view dock for {"mac":"settings","page":"dock","control":"animate","status":"observed","value":"off","snapshot":"…"}. This is the only automated control. Supports matching English and Simplified Chinese layouts. Requires existing native Accessibility access from the isolated /usr/bin/python3 caller. A bundle grant or Peekaboo status cannot establish this. On unavailable follow fix or operate manually via Screen Sharing. Never give SSH, Rex, a shell, terminal or interpreter blanket access.
      #|
      #|For off, substitute the returned snapshot in dockhand mac settings set dock animate on SNAPSHOT --dry-run. Expect preview with the current value and changed indicating a difference. Within one minute omit --dry-run to apply. For on reverse the values. Keep the desktop still. A stale review, focus change or covered switch calls for a new view. No screenshots, coordinate clicks or automatic focusing.
      #|
      #|Expect unchanged with changed false or verified with changed true, the observed value, fresh snapshot and undo such as dockhand mac settings set dock animate off SNAPSHOT. Run view dock again, then run undo and view dock to verify restoration. If the snapshot expires, review again and set the original value. On unverified (changed null), interruption or timeout, inspect before retrying. A press may have taken effect.
      #|
      #|## Read one app locally
      #|
      #|On the target Mac with a trusted PATH run dockhand mac permission ScreenCapture com.apple.screensharing.agent or dockhand mac permission PostEvent com.apple.screensharing.agent. Replace the bundle ID with the app to check. Choose one of {const:APP_SERVICES}. The bundle query for SystemPolicyAllFiles cannot verify the running daemon's signature.
      #|
      #|Example {"mac":"permission","bundle":"org.example.App","service":"Accessibility","source":"tccutil","status":"not_granted","resume":"dockhand mac permission Accessibility org.example.App"}. Status is granted, not_granted (including no record), limited or unavailable with a reason. Source sqlite covers only Screen Sharing on older systems. Unknown source means the interface could not be identified. Check Privacy & Security and run resume to read again. This never requests or resets permissions.
      #|
      #|## Hand off consent and recheck
      #|
      #|Start with dockhand mac settings handoff ScreenCapture org.example.App on the target. Handoff reads the same evidence as permission. It never opens a page or approves anything. Use ScreenCapture, Accessibility, AppleEvents, SystemPolicyAllFiles, RemoteDesktop or PostEvent for com.apple.screensharing.agent. RemoteDesktop has its own page and no direct query here. Its list can be empty with no Add button.
      #|
      #|For an unbundled executable run dockhand mac settings handoff ScreenCapture '/Users/me/work/my sender'. Use the verified absolute path of each executable separately, even for temporary builds. The file must belong to you, be executable, have no links in the path and deny group and other writes. Check again after replacement. Handoff and permission never run the target. Use only nonsecret paths in arguments and reports.
      #|
      #|Example {"mac":"settings","service":"ScreenCapture","path":"/Users/me/work/sender","source":"path","status":"unavailable","reason":"unreadable","effective":"unknown","open":"dockhand mac settings open screen-recording","next":["…"],"resume":"dockhand mac permission ScreenCapture '/Users/me/work/sender'"}. Source path reads only a matching system ScreenCapture record in read-only mode. An unreadable, missing or ambiguous path record stays unavailable. Other path services are unsupported for direct inquiry. Do not expand access to inspect the database.
      #|
      #|For a granted record, skip Settings. Otherwise review next, run open if supplied and verify the destination on Standard Screen Sharing. For an app check its bundle and the exact service. For a file use Add if offered, then Command-Shift-G and its exact path. If missing, use the app’s own request flow. Check the receiving app for app control. Decide in the native UI yourself, including any protected button, password or Touch ID. Restart the app if prompted. Run resume even if you did nothing or cancelled. Only a new observation can report a change. Limited remains partial. Unavailable requires manual verification.
      #|
      #|Effective access remains unknown from a record alone. Run the target’s own diagnostic again from the same path in the intended GUI login. A launch from SSH can be attributed to a different responsible process. Do not grant access to an entire terminal or substitute a bundle for an executable.
      #|
      #|## Compare the exact BoltDisplay sender
      #|
      #|On the target as the console holder, verify the signed native boltdisplay build and its approved SHA-256 independently. Set EXE to the exact canonical path, SHA256 to the reviewed lowercase digest. Keep the same executable in place. Use an owned, protected path under your home or the private BoltDisplay-check.XXXXXX directory immediately under the system Darwin user temp root. Check that root with getconf DARWIN_USER_TEMP_DIR and resolve /var to /private/var. Both temporary directories need mode 700.
      #|
      #|    ~/.local/bin/dockhand mac settings handoff ScreenCapture "$EXE"
      #|    ~/.local/bin/dockhand mac permission ScreenCapture "$EXE"
      #|    ~/.local/bin/dockhand mac settings diagnose "$EXE" "$SHA256"
      #|
      #|Use handoff first, follow the native consent and cancellation steps above, then read back with permission. Only diagnose runs the executable, once for the caller and once in a temporary gui/UID job. The only argument is diagnose. The older URL launcher is unsupported. For a refusal test substitute /bin/sh for "$EXE". Expect usage and exit 2.
      #|
      #|An observed result can have caller {"exit":0,"screenRecording":false,"sessionProtocol":2} and gui {"exit":0,"screenRecording":true,"sessionProtocol":2}. An SSH or Rex false alone is no reason to repeat consent. Never grant to tailscaled, SSH or Rex. On unavailable compare the exits and verify the approved build. On holder_unavailable follow fix, including any cleanup check. Verify pairing, activation, displays and actual frames separately in an authorized control session.
      #|
      #|## Installed Mac
      #|
      #|Run dockhand mac check desk. Expect {"mac":"check","name":"desk","host":"net-a/self","ready":false,"steps":[{"step":"login","status":"pending","fix":"…"}],"resume":"dockhand mac check desk"}. Follow each pending fix with the responsible person, then run resume on the same Mac and account. Check uses live local evidence without opening a local store. Host is the system node ID or null. Verify remote access independently. Local readiness cannot prove ACLs or interactive control. Use dockhand ls and enroll for duties. Use service install as the agent user in a GUI session. The scheduler starts at login, the system daemon at boot.
      #|
      #|Run dockhand mac profile | jq -er .mobileconfig > access.mobileconfig. Upload the generated SystemPolicyAllFiles (Full Disk Access) profile for tailscaled in Hexnode and approve there; this profile never grants Screen Recording or Accessibility. The answer {"mac":"profile","mobileconfig":"…"} requires the running system daemon and its valid designated requirement. Repeat after upgrades. Grant screen recording and input control separately in Sharing. An unreadable permission stays pending.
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
