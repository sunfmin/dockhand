///|
/// Shared by account activation and the acting user's private pin.
let rex_signature : String =
  #|codesign --verify --strict -a "$(uname -m)" -R='identifier "com.superlogical.rex.server" and anchor apple generic and certificate leaf[subject.OU] = AG92C3PT77'

///|
/// Read-only probe, private staging and confirmed reconciliation share the
/// same identity checks. All arguments are positional, never shell source.
let account_script : String =
  #|set -eu -o pipefail
  #|export LC_ALL=C PATH="$PATH:/usr/sbin:/sbin"
  #|umask 077
  #|[[ $(uname -s) == Darwin && $(id -u) == 0 ]] || exit 1
  #|mode=$1 name=$2 base=$3 guid=$4 inode=$5 state=$6 pending=$7
  #|uid=$8
  #|home=/Users/$name
  #|stage=/Users/.dockhand-$guid
  #|[[ -z $guid || $guid =~ ^[A-F0-9-]{36}$ ]] || exit 1
  #|stat_home() {
  #|  local info
  #|  if info=$(stat -f '%HT %u %Lp %d:%i' "$1" 2>&1); then
  #|    printf '%s' "$info"
  #|  else
  #|    [[ $info == *": No such file or directory" ]] || exit 1
  #|    echo absent
  #|  fi
  #|}
  #|if [[ $mode == stage ]]; then
  #|  [[ $pending == add && -n $guid && -z $inode ]] || exit 1
  #|  if [[ $(stat_home "$stage") == absent ]]; then mkdir -m 700 "$stage"; fi
  #|  info=$(stat_home "$stage")
  #|  [[ $info == "Directory 0 700 "* ]] || exit 1
  #|  echo "${info##* }"
  #|  exit
  #|fi
  #|# Include incomplete local records even when the search node omits them.
  #|inventory=$(dscl /Search -list /Users UniqueID)
  #|local_names=$(dscl . -list /Users)
  #|grep -Fxq root <<<"$local_names" || exit 1
  #|awk -v n="$name" -v u="$uid" '
  #|  $1=="root" && $2=="0" {root=1}
  #|  ($2==u || tolower($1)==n) && $1!=n {bad=1}
  #|  END {exit !root || bad}' <<<"$inventory"
  #|grep -Fxq "$name" <<<"$local_names" && present=true || present=false
  #|read_record() {
  #|  record=$(dscl . -read "$home" RecordName GeneratedUID "$@")
  #|  grep -Fxq "RecordName: $name" <<<"$record"
  #|  grep -Fxq "GeneratedUID: $guid" <<<"$record"
  #|}
  #|standard() {
  #|  local groups rights
  #|  read_record UniqueID PrimaryGroupID NFSHomeDirectory UserShell
  #|  grep -Fxq "UniqueID: $uid" <<<"$record"
  #|  grep -Fxq "PrimaryGroupID: 20" <<<"$record"
  #|  grep -Fxq "NFSHomeDirectory: $home" <<<"$record"
  #|  [[ $(id -u "$name") == "$uid" ]] || exit 1
  #|  groups=$(id -G "$name")
  #|  [[ " $groups " == *" 20 "* && " $groups " != *" 80 "* && " $groups " != *" 0 "* ]] || exit 1
  #|  if rights=$(sudo -n -l -U "$name" 2>&1); then exit 1; fi
  #|  [[ $rights == "User $name is not allowed to run sudo on "* ]] || exit 1
  #|}
  #|if $present; then
  #|  [[ -n $guid && $state != removed ]] || exit 1
  #|  if [[ $pending == add ]]; then
  #|    read_record
  #|    awk -v n="$name" -v u="$uid" '$1==n && NF>1 && $2!=u {exit 1}' <<<"$inventory"
  #|  else
  #|    standard
  #|    case "$state:$pending" in
  #|      active:) grep -Fxq 'UserShell: /bin/zsh' <<<"$record" ;;
  #|      active:suspend|suspended:resume) grep -Eq '^UserShell: (/bin/zsh|/usr/bin/false)$' <<<"$record" ;;
  #|      suspended:|suspended:remove) grep -Fxq 'UserShell: /usr/bin/false' <<<"$record" ;;
  #|      *) exit 1 ;;
  #|    esac
  #|  fi
  #|else
  #|  [[ $state == absent || $state == removed || $pending == remove ]] || exit 1
  #|  if grep -Eiq "^$name([[:space:]]|$)" <<<"$inventory"; then exit 1; fi
  #|  if id -u "$name" >/dev/null 2>&1; then exit 1; fi
  #|fi
  #|info=$(stat_home "$home")
  #|if [[ $info == absent ]]; then
  #|  [[ $state == absent ]] || exit 1
  #|  if [[ -n $inode ]]; then
  #|    [[ $(stat_home "$stage") == "Directory 0 700 $inode" ]] || exit 1
  #|  fi
  #|else
  #|  [[ -n $inode ]] || exit 1
  #|  if [[ $state == removed || ( $pending == remove && $present == false ) ]]; then
  #|    [[ $info == "Directory 0 700 $inode" ]] || exit 1
  #|  elif [[ $info != "Directory $uid 700 $inode" ]]; then
  #|    [[ $pending == add || $pending == remove ]] || exit 1
  #|    [[ $info == "Directory 0 700 $inode" ]] || exit 1
  #|  fi
  #|fi
  #|work() {
  #|  ps -ax -o uid=,ruid= | awk -v u="$uid" '
  #|    function valid(id) {return id ~ /^([0-9]+|-2)$/}
  #|    NF!=2 || !valid($1) || !valid($2) {bad=1}
  #|    $1==u || $2==u {busy=1}
  #|    END {if (!NR || bad) exit 1; print busy?"busy":"idle"}'
  #|}
  #|busy=$(work) || exit 1
  #|if [[ $state == absent ]]; then
  #|  if ! $present; then [[ $busy == idle ]] || exit 1; fi
  #|  netstat -an | awk -v b="$base" '
  #|    $1=="Proto" {header=1}
  #|    $1~/^(tcp|udp)/ {
  #|      n=split($4,a,"."); p=a[n]
  #|      if (p!="*" && (p!~/^[0-9]+$/ || (p>=b && p<b+100))) bad=1
  #|    }
  #|    END {exit !header || bad}'
  #|fi
  #|if [[ $mode == probe ]]; then echo "$busy"; exit; fi
  #|user_path=/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin
  #|as_user() {
  #|  sudo -n -u "#$uid" /usr/bin/env -i HOME="$home" USER="$name" LOGNAME="$name" SHELL=/bin/zsh DEV_PORT_BASE="$base" DEV_PORT_END="$((base+99))" PATH="$user_path" "$@"
  #|}
  #|# A new UID cannot yet use sudo. Require access for every class and
  #|# reject ACLs, writable ancestors and indirect directory links.
  #|protected_kind() {
  #|  local path=$1 rows
  #|  while [[ -n $path ]]; do
  #|    path=${path%/*}
  #|    set -- "$@" "${path:-/}"
  #|  done
  #|  rows=$(ls -ldnef "$@") || return 1
  #|  awk -v count="$#" '
  #|    NR==1 {kind=substr($1,1,1)}
  #|    $3!="0" || (NR==1 ? $1!~/^(-r[-w]xr-xr-x|lrwxr[-w]xr[-w]x)@?$/ : $1!~/^dr[-w]xr-xr-x@?$/) {bad=1}
  #|    END {if (bad || NR!=count) exit 1; print kind}' <<<"$rows"
  #|}
  #|trusted_rex() {
  #|  local file=$1 kind
  #|  kind=$(protected_kind "$file") || return 1
  #|  if [[ $kind == l ]]; then
  #|    file=$(readlink "$file") || return 1
  #|    [[ $file == /* && $file != */../* && $file == */rex ]] || return 1
  #|    kind=$(protected_kind "$file") || return 1
  #|  fi
  #|  [[ $kind == - ]] || return 1
  $|  \{rex_signature} "$file" >/dev/null || return 1
  #|  if [[ $state == suspended ]]; then as_user /bin/test -x "$file" || return 1; fi
  #|  echo "$file"
  #|}
  #|find_rex() {
  #|  local dir
  #|  for dir in ${user_path//:/ }; do
  #|    trusted_rex "$dir/rex" 2>/dev/null && return
  #|  done
  #|  return 1
  #|}
  #|if [[ $mode == activate ]]; then
  #|  if find_rex >/dev/null; then echo "$busy"; else echo no-rex; fi
  #|  exit
  #|fi
  #|if [[ $mode == machine ]]; then
  #|  ioreg -rd1 -c IOPlatformExpertDevice | awk -F'"' '/"IOPlatformUUID"/ {print $4}'
  #|  exit
  #|fi
  #|if [[ $mode == dev ]]; then
  #|  if [[ ${10} == accept ]]; then
  #|    who | awk -v n="$name" '$1==n {found=1} END {exit !found}'
  #|  fi
  #|  [[ $state == active && -z $pending ]] || exit 1
  #|  shift 8
  #|  as_user python3 -I -S -c "$@"
  #|  exit
  #|fi
  #|[[ $mode == apply && -n $guid && -n $inode ]] || exit 1
  #|set_field() { dscl . -create "$home" "$1" "$2" >/dev/null; }
  #|case $pending in
  #|  add|resume)
  #|    rex=$(find_rex) || exit 1
  #|    if [[ $pending == add ]]; then
  #|      if ! $present; then set_field GeneratedUID "$guid"; fi
  #|      read_record
  #|      set_field UserShell /usr/bin/false
  #|      set_field Password '*'
  #|      set_field PrimaryGroupID 20
  #|      set_field NFSHomeDirectory "$home"
  #|      set_field UniqueID "$uid"
  #|      standard
  #|      if [[ $info == absent ]]; then mv -n "$stage" "$home"; fi
  #|      if [[ $(stat_home "$home") == "Directory 0 700 $inode" ]]; then
  #|        chown "$uid:20" "$home"
  #|      fi
  #|    fi
  #|    [[ $(stat_home "$home") == "Directory $uid 700 $inode" ]] || exit 1
  #|    # Nothing below a user-writable path is opened or executed as root.
  #|    endpoint=$(as_user /bin/bash -c '
  #|      set -eu
  #|      umask 077
  #|      cd "$HOME"
  #|      if [[ $1 == add ]]; then
  #|        tmp=$(mktemp .zshenv.XXXXXXXX)
  #|        printf "%s\n" "unset REX_SERVER REX_BLOCK REX_CONFIG" "export DEV_PORT_BASE=$DEV_PORT_BASE DEV_PORT_END=$DEV_PORT_END" "export PATH=$HOME/.local/bin:$PATH" > "$tmp"
  #|        mv -n "$tmp" .zshenv
  #|        if [[ -e $tmp ]]; then
  #|          [[ -f .zshenv && ! -L .zshenv ]] || exit 1
  #|          cmp -s "$tmp" .zshenv
  #|          rm "$tmp"
  #|        fi
  #|      fi
  #|      exec "$2" server start --socket-mode 0600 --json
  #|    ' dockhand "$pending" "$rex" | plutil -extract endpoint raw -o - -)
  #|    [[ $endpoint == "unix://$home/Library/Application%20Support/rex/server.sock" ]] || exit 1
  #|    standard
  #|    set_field UserShell /bin/zsh ;;
  #|  suspend)
  #|    [[ $busy == idle ]] || exit 1
  #|    set_field UserShell /usr/bin/false ;;
  #|  remove)
  #|    [[ $busy == idle && $state == suspended ]] || exit 1
  #|    if $present; then
  #|      chown 0:0 "$home"
  #|      [[ $(stat_home "$home") == "Directory 0 700 $inode" ]] || exit 1
  #|      standard
  #|      grep -Fxq "UserShell: /usr/bin/false" <<<"$record"
  #|      # A failed ps can still feed awk enough rows to print idle.
  #|      busy=$(work) || exit 1
  #|      [[ $busy == idle ]] || exit 1
  #|      dscl . -delete "$home" >/dev/null
  #|    fi ;;
  #|  *) exit 1 ;;
  #|esac
  #|echo applied
