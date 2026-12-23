///|
/// Resolve the program launchd actually runs. Never use a PATH lookup
/// for a grant. Verify the code on disk before reading its requirement.
async fn daemon_signature() -> (String, String)? {
  guard mac_probe(
      daemon_program +
      (
        #|set -o pipefail
        #|export PATH="$PATH:/usr/sbin:/sbin"
        #|job=$(launchctl print system/com.tailscale.tailscaled) || exit 1
        #|p=$(program) || exit 1
        #|printf '%s\n' "$p"
        #|codesign -dr - "$p" | sed -n 's/^#* *designated => //p'
      ),
      [],
    )
    is Some(text) &&
    text.split("\n").collect() is [path, req] &&
    req != "" &&
    req.iter().all(c => c >= ' ') else {
    return None
  }
  Some((path.to_owned(), req.to_owned()))
}

///|
async fn tcc_count(condition : String) -> Result[String, String] {
  inspect_local("sqlite3", [
    "-readonly",
    "-batch",
    "-noheader",
    "-list",
    "-init",
    "/dev/null",
    "/Library/Application Support/com.apple.TCC/TCC.db",
    "SELECT count(*) FROM access WHERE auth_value=2 AND \{condition}",
  ])
}

///|
async fn tcc(condition : String) -> Bool {
  tcc_count(condition) is Ok(result) && result.trim() == "1"
}

///|
/// A path match alone survives a daemon upgrade. Compare the actual
/// binary requirement in the grant with the freshly compiled one.
async fn full_disk() -> Bool {
  guard daemon_signature() is Some((path, req)) &&
    mac_probe(
      (
        #|set -o pipefail
        #|printf '%s' "$1" | csreq -r- -b /dev/stdout | od -An -v -tx1 | tr -d ' \n'
      ),
      [req],
    )
    is Some(hex) &&
    hex.has_prefix("fade0c00") &&
    hex.iter().all(c => c is ('a'..<='f' | '0'..<='9')) else {
    return false
  }
  tcc(
    "service='kTCCServiceSystemPolicyAllFiles' AND client_type=1 AND client='\{path}' AND csreq=X'\{hex}'",
  )
}

///|
fn profile(path : String, requirement : String) -> String {
  let req = requirement
    .replace(old="&", new="&amp;")
    .replace(old="<", new="&lt;")
    .replace(old=">", new="&gt;")
  (
    $|<?xml version="1.0" encoding="UTF-8"?>
    $|<plist version="1.0"><dict>
    $|<key>PayloadType</key><string>Configuration</string>
    $|<key>PayloadScope</key><string>System</string>
    $|<key>PayloadIdentifier</key><string>org.dockhand.hexnode</string>
    $|<key>PayloadDisplayName</key><string>Dockhand Tailscale SSH</string>
    $|<key>PayloadUUID</key><string>990E274D-3635-4BE4-98BA-117581770EEF</string>
    $|<key>PayloadVersion</key><integer>1</integer>
    $|<key>PayloadContent</key><array><dict>
    $|<key>PayloadType</key><string>com.apple.TCC.configuration-profile-policy</string>
    $|<key>PayloadIdentifier</key><string>org.dockhand.hexnode.tailscaled</string>
    $|<key>PayloadDisplayName</key><string>tailscaled Full Disk Access</string>
    $|<key>PayloadUUID</key><string>DEBE543E-BF5F-414D-8B45-D140A4541F29</string>
    $|<key>PayloadVersion</key><integer>1</integer>
    $|<key>Services</key><dict><key>SystemPolicyAllFiles</key><array><dict>
    $|<key>IdentifierType</key><string>path</string>
    $|<key>Identifier</key><string>\{path}</string>
    $|<key>CodeRequirement</key><string>\{req}</string>
    $|<key>StaticCode</key><false/>
    $|<key>Authorization</key><string>Allow</string>
    $|</dict></array></dict></dict></array></dict></plist>
  )
}
