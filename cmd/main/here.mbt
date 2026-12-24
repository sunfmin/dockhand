///|
fn here_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "here",
    group="Run by the account holder",
    text=(
      #|Locate the user, deliver a file, page or text, or connect to your Mac with Screen Sharing (view-only ARD login and optional one-time lock-screen unlock; never clicks UI or approves privacy/TCC prompts). Run dockhand here status first on the executing Mac with /usr/bin/python3 3.9+. All holder commands go first without --server or --db.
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
      #|For Apple's viewer work on the Mac in front of you. In a foreground Terminal or iTerm check dockhand here status for desktop true. A probe over SSH or Rex tests the route from the executing Mac. For a different viewing Mac, repeat these steps there with its own route. Never send a server's vnc URL to the phone. For iPhone use the Rex steps below.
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
      #|## From iPhone in Rex
      #|
      #|Stay in the connected Rex app on the phone. Use the Mac running your local Rex server, including a background pane or SSH under your own account. This requires a trusted rex on PATH (Rex 1.0.1), the default local Unix socket, localhost forwarding, lsof and a modern browser with WebSocket and Web Crypto on localhost. For Rex see https://www.superlogical.com/rex/download and check rex version and rex server status --json. Remote Rex servers, other accounts, unpaired apps and FileVault preboot are unsupported.
      #|
      #|1. Install and verify the viewer once as below. Probe the route from this Mac first. For SOCKS, this account must own the loopback proxy connection. Direct connections must reach a remote address.
      #|2. Confirm the intended pane with rex block ls -A --short=false. Confirm the phone's full connected app ID with rex client ls --short=false -s FULL_BLOCK_ID. Use the block: and client: prefixes. Check with the holder even if only one device appears. Never infer the phone from focus, labels or inherited variables.
      #|3. Run dockhand here screen mini.family.ts.net --tailhopper "$HOME/homebrew/var/tailhopper/tailhopper.json" --client FULL_ID --block FULL_BLOCK_ID. The same last four arguments replace --local after --direct or --socks-port PORT. Keep the command running. Rex opens the viewer on the phone automatically. No address to type or share.
      #|4. Confirm the target yourself. Authenticate only in noVNC and the Mac login window. Never put credentials in a URL, command or reply. Check the desktop yourself and keep the viewer in front. Switching away can disconnect and lock again immediately. Dockhand leaves automatic locking alone.
      #|
      #|requested means Rex accepted the open request. page means the HTML was served. websocket means an upgrade was accepted. rfb means a greeting arrived from TCP 5900. None proves rendering, identity, login, unlock or a continuing session. The one-use viewer waits 90 seconds for the browser, allows 10 seconds for the target and ends after at most one hour of forwarding. Close the viewer or press Ctrl-C. After closed, stopped, refusal or timeout recheck the app and rerun for a new session. Do not reload an old page.
      #|
      #|### Install the Rex viewer on the operating Mac
      #|
      #|Keep the original archives in your private home. No runtime download or pip install. The check and each launch verify pinned SHA-256 digests before use. If a check fails verify file ownership and permissions, review the sources and replace only the affected file.
      #|
      #|    (set -e
      #|    umask 077
      #|    mkdir -p "$HOME/.dockhand/viewer"
      #|    cd "$HOME/.dockhand/viewer"
      #|    curl -qfsS https://codeload.github.com/novnc/noVNC/zip/refs/tags/v1.7.0 -o noVNC-1.7.0.zip
      #|    curl -qfsSO https://files.pythonhosted.org/packages/04/4b/29cac41a4d98d144bf5f6d33995617b185d14b22401f75ca86f384e87ff1/h11-0.16.0-py3-none-any.whl
      #|    curl -qfsSO https://files.pythonhosted.org/packages/78/58/e860788190eba3bcce367f74d29c4675466ce8dddfba85f7827588416f01/wsproto-1.2.0-py3-none-any.whl
      #|    dockhand here screen --check-viewer)
      #|
      #|Expect stage verified and viewer noVNC 1.7.0. This checks local files only.
      #|
      #|## One login to your own registered Mac
      #|
      #|Use only your own devices and same short login on both Macs. Grant one attempt at a time. You need a completed console session, system Screen Sharing with access for this user, and quiet batch SSH on port 22 under the existing key. No FileVault, login window, new account or other user's session. The SSH stream carries Screen Sharing to target loopback. The probe above alone cannot establish identity.
      #|
      #|### Register the destination privately
      #|
      #|1. At the trusted target, install the reviewed Dockhand release at ~/.local/bin/dockhand. For example set BINARY to the verified release file, then run mkdir -p "$HOME/.local/bin" and install -m 700 "$BINARY" "$HOME/.local/bin/dockhand". No Homebrew or login PATH is required there. Run ~/.local/bin/dockhand here screen-id. Verify uid against id -u and the console. Keep pin, the machine and account fingerprint. Ignore session, user, cycle and lock when registering.
      #|2. On the operating Mac confirm the full DNS name and the exact already trusted SSH host public key independently. Use the two public fields ssh-ed25519 and its base64 data. Never accept a new key from this connection. Verify the trusted PATH for dockhand, optokens, node and rex. SSH ignores config aliases and uses default key locations. For Tailhopper check the single matching network and ownership of its SOCKS peer.
      #|3. Run umask 077 and mkdir -p "$HOME/.dockhand/screens". In your private editor create ~/.dockhand/screens/mini.family.ts.net.json with mode 600. Replace the example host in the filename, the UID, pin and public key. Supply the exact existing optokens service and account labels. Use nonsecret labels. Keep all values of Secret fields outside this file.
      #|
      #|    {"uid":501,"pin":"REPLACE_WITH_SCREEN_ID_PIN","key":"ssh-ed25519 REPLACE_WITH_TRUSTED_PUBLIC_DATA","route":["--direct"],"service":"screen","account":"mini"}
      #|
      #|For Tailhopper set route to ["--tailhopper","/Users/me/homebrew/var/tailhopper/tailhopper.json"] using your absolute path. For a fixed SOCKS route use ["--socks-port","1080"]. Route changes require a new review. Remove this registration to revoke future use. Stop a live attempt with Ctrl-C.
      #|
      #|### Authorize one connection
      #|
      #|Install the pinned viewer above. In its private directory install Playwright Core with trusted Node 22+ and npm. Run these once.
      #|
      #|    (set -e
      #|    umask 077
      #|    cd "$HOME/.dockhand/viewer"
      #|    npm install --no-save --ignore-scripts playwright-core@1.65.1
      #|    node node_modules/playwright-core/cli.js install chromium --only-shell)
      #|
      #|Use the default optokens configuration in ~/.config/optokens with the sealed Copy initialized. Check optokens doctor, optokens status and optokens list privately. Do not change this Secret elsewhere during enrollment. A matching static Secret has exactly Host (lowercase full DNS name), Username (short name) and Password. The client accepts up to 63 UTF-8 bytes per login field. Never share the values or one-time link in a terminal or reply.
      #|
      #|    dockhand here screen mini.family.ts.net --direct --login-once --hold 660
      #|
      #|For first use append --local in foreground Terminal, or use the exact phone and pane from the Rex steps. For example with the registered Tailhopper route, run the following on the operating Mac.
      #|
      #|    dockhand here screen "$FQDN" --tailhopper "$CONFIG" --login-once --hold 660 --client "$CLIENT" --block "$BLOCK"
      #|
      #|Only a missing entry needs delivery. The holder fills the native optokens form within ten minutes. Enter all three fields. Unrelated pending changes stay staged. A local miss triggers a separate vault check. Resolve a conflicting staged change or deletion independently. A new entry stays staged. Review optokens status. Dockhand never pushes. If delivery fails recheck the name and list before authorizing anything else.
      #|
      #|Expect connected after one native authentication. A desktop event reports locked, unlocked, relocked or unknown. An absent lock flag on 27.2 stays unknown. Verify the screen before acting. By default Dockhand never types into the lock screen. The operating Mac holds the view-only connection even if the phone switches apps. Keep the process running until work ends, at most 1 to 900 seconds as specified by --hold. Ctrl-C closes it early. The disconnected event rechecks the original console. Check again at the Mac on unknown. Automatic locking remains enabled.
      #|
      #|### Optional lock screen entry
      #|
      #|    dockhand here screen "$FQDN" --tailhopper "$CONFIG" --login-once --unlock-once --hold 660
      #|
      #|Use this only if you accept the risk that focus can change between the last check and typing, exposing the password. Verification and input are not atomic. Keep others off the console. Update both Dockhand binaries including the target copy. Use the existing local Secret without enrollment options. Requires the same locked session, a printable ASCII password, the Simplified Chinese password and Touch ID prompts and local Apple Vision. The holder may move the pointer once without clicking to wake the display.
      #|
      #|After authentication Dockhand checks the short name, empty field and blinking caret. It types the verified password and Return at most once, then resumes view-only mode. The hold includes these checks. The submitted event means the keys were sent. A null submitted field means the receipt is missing. Only an explicit unlocked observation confirms unlock. On handoff, lost, unknown or interruption verify the console yourself. Input may have started. Never retry automatically. Neither --login-once nor --unlock-once clicks UI buttons, drags apps, opens System Settings or enters passwords into privacy/TCC or Screen Recording prompts: any separate prompt or permission approval requires manual holder operation via --resume or Apple Screen Sharing.
      #|
      #|For a separate challenge, confirm the original host, user and focused field yourself. Use the session reference from next on the same route. This opens the manual phone viewer after checking the same boot and login. It does not read optokens. Handle Touch ID at the Mac. On authentication failure or changed identity stop and investigate without retrying.
      #|
      #|    dockhand here screen "$FQDN" --tailhopper "$CONFIG" --resume "$SESSION" --client "$CLIENT" --block "$BLOCK"
      #|
      #|For a refusal test run dockhand here screen mini.example.invalid --direct --login-once --hold 901. Expect exit 1 before network or vault access. For exact app approval and readback on the target see dockhand mac settings --help.
      #|
      #|## Authenticate in Apple Screen Sharing
      #|
      #|A probe reads only a 12-byte RFB greeting. Expect for example {"stage":"rfb","banner":"RFB 003.889"}. Follow fix on failure or a 10-second connection timeout. Verify the target and choose Standard. Enter credentials only in Apple's app. If already logged in, choose your session and unlock if required. At the system login window sign in with an authorized Mac account. Confirm the intended desktop yourself. No stage proves identity or login.
    ),
  )
}
