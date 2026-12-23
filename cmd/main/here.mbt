///|
fn here_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "here",
    group="Run by the account holder",
    text=(
      #|Locate the user and show a file, page or text safely. Run dockhand here status first on the executing Mac with /usr/bin/python3 3.9+. All holder commands go first without --server or --db.
      #|
      #|Example {"account":"ana","uid":600,"role":"standard","console":"self","ssh":true,"rex":false,"location":"ssh","desktop":false}. Over SSH run dockhand mac desktop status to check your GUI login even if desktop is false. Role can also be admin, root or unknown. Console is self, other, empty or unknown. Rex takes precedence over SSH for location. Check both flags. An absent SSH variable proves nothing.
      #|
      #|## Local
      #|
      #|After confirming the user is at this Mac use dockhand here open ./report.pdf --local or printf '%s' 'text' | dockhand here copy --local. Requires desktop true in a foreground Terminal or iTerm session with the same console UID. Background, multiplexed and unknown sessions should use explicit Rex delivery or reply with the full text. A local clipboard write replaces the previous contents.
      #|
      #|## Remote
      #|
      #|Use a trusted rex on PATH on the intended server. Check rex whoami --json and rex client ls --short=false with the holder. Verify the device and its full connected ID even with one app. Labels can repeat. Never choose by focus. Inside a Rex pane check rex client ls --short=false -s "$REX_BLOCK". In a reused or background session first verify the intended pane independently, then append --block FULL_BLOCK_ID to scope the live check to its session.
      #|
      #|Run dockhand here open ./report.html --client FULL_ID or dockhand here open https://example.org --client FULL_ID. Rex downloads files to that client. Give the full remote text in your reply or open a reviewed .txt file the same way. Avoid secrets. For relative assets serve just a public preview directory with python3 -m http.server 8765 --bind 127.0.0.1 --directory ./preview and use dockhand here open http://localhost:8765/index.html --client FULL_ID. Other local users can reach that port. Verify rendering on the client and stop your server with Ctrl-C.
      #|
      #|Success gives {"delivered":"rex","client":"…"} or delivered desktop or clipboard. On holder_unavailable (exit 1) follow fix and recheck the app before retrying. A timeout can follow delivery. Close the view and remove received copies on that device. Delivery cannot be recalled.
    ),
  )
}
