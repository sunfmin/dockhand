///|
fn here_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "here",
    group="Run by the account holder",
    text=(
      #|Locate the user, deliver a file, page or text, or connect to your Mac with Screen Sharing. Run dockhand here status first on the executing Mac with /usr/bin/python3 3.9+. All holder commands go first without --server or --db.
      #|
      #|Example {"account":"ana","uid":600,"role":"standard","console":"self","ssh":true,"rex":false,"location":"ssh","desktop":false}. Over SSH run dockhand mac desktop status to check your GUI login even if desktop is false. Role can also be admin, root or unknown. Console is self, other, empty or unknown. Rex takes precedence over SSH for location. Check both flags. An absent SSH variable proves nothing.
      #|
      #|## Local
      #|
      #|After confirming the user is at this Mac use dockhand here open ./report.pdf --local or printf '%s' 'text' | dockhand here copy --local. Requires desktop true in a foreground Terminal or iTerm session with the same console UID. Background, multiplexed and unknown sessions should use explicit Rex delivery or reply with the full text. A local clipboard write replaces the previous contents.
      #|
      #|## Remote delivery with Rex
      #|
      #|Use a trusted rex on PATH on the intended server. Check rex whoami --json and rex client ls --short=false with the holder. Verify the device and its full connected ID even with one app. Labels can repeat. Never choose by focus. Inside a Rex pane check rex client ls --short=false -s "$REX_BLOCK". In a reused or background session first verify the intended pane independently, then append --block FULL_BLOCK_ID to scope the live check to its session.
      #|
      #|Run dockhand here open ./report.html --client FULL_ID or dockhand here open https://example.org --client FULL_ID. Rex downloads files to that client. Give the full remote text in your reply or open a reviewed .txt file the same way. Avoid secrets. For relative assets serve just a public preview directory with python3 -m http.server 8765 --bind 127.0.0.1 --directory ./preview and use dockhand here open http://localhost:8765/index.html --client FULL_ID. Other local users can reach that port. Verify rendering on the client and stop your server with Ctrl-C.
      #|
      #|Success gives {"delivered":"rex","client":"…"} or delivered desktop or clipboard. On holder_unavailable (exit 1) follow fix and recheck the app before retrying. A timeout can follow delivery. Close the view and remove received copies on that device. Delivery cannot be recalled.
      #|
      #|## Standard Screen Sharing
      #|
      #|Use only your authorized Mac, awake and past FileVault preboot. Tailhopper on the target cannot run at preboot. If Screen Sharing is off or your account lacks access, have the owner or authorized MDM administrator enable sharing and grant access first. Dockhand changes no settings. Standard mode uses TCP 5900. No SSH login or target Rex is needed.
      #|
      #|Work on the Mac in front of you. In a foreground Terminal or iTerm check dockhand here status for desktop true. A probe over SSH or Rex tests the route from the executing Mac. For a different viewing Mac, repeat these steps there with its own route. Never send a server's loopback URL to a different device.
      #|
      #|### Direct
      #|
      #|1. Check the exact DNS name or IP address. Run dockhand here screen studio.local --direct --probe.
      #|2. After checking the RFB greeting run dockhand here screen studio.local --direct --local. The requested stage means macOS accepted the request to open the vnc URL.
      #|
      #|### Via Tailhopper
      #|
      #|1. Verify the full MagicDNS name and the existing Tailhopper network on this Mac. Use the absolute path to your own tailhopper.json under your home directory. Run dockhand here screen mini.family.ts.net --tailhopper "$HOME/homebrew/var/tailhopper/tailhopper.json" --probe. Exactly one array entry with user_enabled true must claim a matching MagicDNS suffix on whole labels.
      #|2. Run dockhand here screen mini.family.ts.net --tailhopper "$HOME/homebrew/var/tailhopper/tailhopper.json" --local. Alternatively replace the entire --tailhopper option and path in both steps with --socks-port 1080 using the verified local SOCKS5 port. The proxy must listen on 127.0.0.1. The proxy resolves the name. There is no fallback.
      #|3. To start the forwarder without opening an app, replace --local with --url-only on either proxy route. This works in the background, including Rex and SSH. Open the URL manually in Apple Screen Sharing under the same account on the very same Mac that ran the command.
      #|4. Keep the terminal open. The listening event gives the temporary vnc://127.0.0.1:PORT for Screen Sharing on this Mac. Only one connection is accepted, checked against your UID with lsof. It expires after 60 seconds without a client. Disconnect or press Ctrl-C to stop and rerun for a fresh URL. Discard old URLs.
      #|
      #|## Authenticate in Apple Screen Sharing
      #|
      #|A probe reads only a 12-byte RFB greeting. Expect for example {"stage":"rfb","banner":"RFB 003.889"}. Follow fix on failure or a 10-second connection timeout. Verify the target and choose Standard. Enter credentials only in Apple's app. If already logged in, choose your session and unlock if required. At the system login window sign in with an authorized Mac account. Confirm the intended desktop yourself. No stage proves identity or login.
    ),
  )
}
