///|
/// A launchd label alone is insufficient evidence for a firewall or
/// privacy exception. Keep the path safe for JSON, XML and SQLite.
let daemon_program : String =
  #|program() {
  #|  local p
  #|  grep -Eq '^[[:space:]]*state = running$' <<<"$job" || return 1
  #|  p=$(sed -n 's/^[[:space:]]*program = //p' <<<"$job")
  #|  [[ $p =~ ^/(usr/local|Library|opt)/[a-zA-Z0-9_./-]*tailscaled$ && $p == */tailscaled && $p != */../* ]] || return 1
  #|  codesign --verify "$p" || return 1
  #|  printf '%s' "$p"
  #|}
  #|

///|
/// One program for the target, before and after installation. Only the
/// validated DNS label varies. Child output stays inside the probes.
/// An installed confirmation supplies the exact repair names reviewed.
fn mac_script(name : String) -> String {
  "#!/bin/bash\nname=" +
  name +
  "\n" +
  daemon_program +
  (
    #|set -u -o pipefail
    #|export LC_ALL=C PATH="$PATH:/usr/sbin:/sbin:/usr/local/bin:/usr/libexec/ApplicationFirewall"
    #|case "${1:---dry-run}" in
    #|  --apply|--dry-run) mode=${1:---dry-run} ;;
    #|  *) echo '{"error":"Use --dry-run or --apply"}'; exit 2 ;;
    #|esac
    #|[[ $(uname -s) == Darwin ]] || { echo '{"error":"Run on macOS"}'; exit 2; }
    #|if (( $# )); then shift; fi
    #|only=" $* "
    #|admin=false
    #|[[ $(id -u) == 0 ]] && admin=true
    #|changed=false
    #|comma=
    #|printf '{"name":"%s","steps":[' "$name"
    #|step() {
    #|  local key=$1 fix=$2 status=pending repair=false
    #|  if "check_$key" >/dev/null 2>&1; then
    #|    status=ready
    #|  elif $admin && declare -F "set_$key" >/dev/null &&
    #|       [[ $only == '  ' || $only == *" $key "* ]] &&
    #|       { ! declare -F "can_$key" >/dev/null || "can_$key" >/dev/null 2>&1; }; then
    #|    repair=true
    #|    if [[ $mode == --dry-run ]]; then
    #|      changed=true
    #|    else
    #|      if "set_$key" >/dev/null 2>&1; then changed=true; fi
    #|      if "check_$key" >/dev/null 2>&1; then status=ready; changed=true; fi
    #|    fi
    #|  fi
    #|  printf '%s{"step":"%s","status":"%s","repair":%s' "$comma" "$key" "$status" "$repair"
    #|  [[ $status == ready ]] || printf ',"fix":"%s"' "$fix"
    #|  printf '}'
    #|  [[ $key == boot && $status == ready ]] && running=true
    #|  [[ $key == login && $status == ready ]] && online=true
    #|  comma=,
    #|}
    #|check_admin() { $admin; }
    #|write() { "$@" && changed=true; }
    #|check_name() {
    #|  local k
    #|  for k in ComputerName LocalHostName HostName; do
    #|    [[ $(scutil --get "$k") == "$name" ]] || return 1
    #|  done
    #|}
    #|set_name() {
    #|  local k
    #|  for k in ComputerName LocalHostName HostName; do
    #|    [[ $(scutil --get "$k") == "$name" ]] || write scutil --set "$k" "$name" || return 1
    #|  done
    #|}
    #|power=(sleep 0 disksleep 0 displaysleep 0 powernap 0 autorestart 1 womp 1 standby 0 lowpowermode 0 ttyskeepawake 1 tcpkeepalive 1)
    #|check_power() {
    #|  pmset -g | awk -v want="${power[*]}" '
    #|    {seen[$1]=$2}
    #|    END {n=split(want,a); for(i=1;i<n;i+=2) if(!(a[i] in seen) || seen[a[i]]!=a[i+1]) exit 1}'
    #|}
    #|set_power() { pmset -a "${power[@]}"; }
    #|updates=/Library/Preferences/com.apple.SoftwareUpdate
    #|check_updates() {
    #|  [[ $(defaults read "$updates" CriticalUpdateInstall) == 1 &&
    #|     $(defaults read "$updates" AutomaticallyInstallMacOSUpdates) == 0 ]]
    #|}
    #|set_updates() {
    #|  write defaults write "$updates" CriticalUpdateInstall -bool true &&
    #|  defaults write "$updates" AutomaticallyInstallMacOSUpdates -bool false
    #|}
    #|daemon=com.tailscale.tailscaled
    #|plist=/Library/LaunchDaemons/$daemon.plist
    #|staged() {
    #|  [[ $(plutil -extract Label raw -o - "$plist") == "$daemon" ]] &&
    #|  [[ $(plutil -extract RunAtLoad raw -o - "$plist") == true || $(plutil -extract KeepAlive raw -o - "$plist") == true ]]
    #|}
    #|check_boot() {
    #|  job=$(launchctl print "system/$daemon") && staged && tsd=$(program)
    #|}
    #|can_boot() {
    #|  launchctl print "system/$daemon"
    #|  [[ $? == 113 ]] && staged && ! stat /Applications/Tailscale.app
    #|}
    #|set_boot() {
    #|  write launchctl enable "system/$daemon" && launchctl bootstrap system "$plist"
    #|}
    #|check_login() {
    #|  $running && tailscale status --json | plutil -extract BackendState raw -o - - | grep -x Running
    #|}
    #|check_ssh() {
    #|  $online && tailscale debug prefs | plutil -extract RunSSH raw -o - - | grep -x true
    #|}
    #|check_firewall() {
    #|  socketfilterfw --getglobalstate | grep 'State = 1' &&
    #|  socketfilterfw --getstealthmode | grep -i 'enabled'
    #|}
    #|check_allow() {
    #|  [[ -n $tsd ]] && socketfilterfw --listapps | awk -v p="$tsd" '
    #|    $3==p {if(getline>0) ok=/Allow incoming/} END {exit !ok}'
    #|}
    #|can_allow() { [[ -n $tsd ]]; }
    #|set_allow() {
    #|  [[ -n $tsd ]] && write socketfilterfw --add "$tsd" && socketfilterfw --unblockapp "$tsd"
    #|}
    #|check_screen() { launchctl print system/com.apple.screensharing; }
    #|set_screen() {
    #|  write launchctl enable system/com.apple.screensharing &&
    #|  launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist
    #|}
    #|tsd=
    #|running=false
    #|online=false
    #|step admin 'Use an approved root console or Hexnode for system changes.'
    #|step name 'Set ComputerName, LocalHostName and HostName to the chosen label.'
    #|step updates 'Allow critical updates and schedule macOS upgrades manually.'
    #|step power 'Apply desktop pmset settings. Check pmset -g cap for unsupported keys.'
    #|step boot 'Check for a conflicting desktop app. Deploy the approved open source CLI and com.tailscale.tailscaled LaunchDaemon with RunAtLoad via Hexnode. Retry after startup.'
    #|step login "At the console inspect tailscale status. Only if logged out, run tailscale up --hostname=$name and finish browser approval."
    #|step ssh 'Confirm a separate console and both ACLs. Drain tailnet SSH sessions before running tailscale set --ssh there. Recheck from a second device.'
    #|step allow 'Allow only the running tailscaled path in Application Firewall. Use MDM if managed.'
    #|step firewall 'After verifying the daemon exception and alternate access, enable the firewall and stealth mode at the console or in MDM.'
    #|step screen 'Enable Screen Sharing for authorized users in System Settings > Sharing.'
    #|printf '],"changed":%s' "$changed"
    #|printf ',"program":"%s"' "$tsd"
    #|if $changed; then printf ',"undo":null,"irreversible":"No prior macOS settings or access rules are retained. Restore manually from the console."'; fi
    #|printf '}\n'
  )
}
