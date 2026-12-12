///|
/// One profile per pin keeps the previous key pair available during a
/// rollback. The DERP server itself gets only systemd's credential copies.
fn key_unit(db : String, r : @core.Route) -> String {
  let profile = "dockhand-derp-" + r.pin
  (
    $|[Unit]
    $|Description=Load Dockhand DERP credentials for \{db}
    $|StopWhenUnneeded=yes
    $|[Service]
    $|Type=oneshot
    $|RemainAfterExit=yes
    $|UMask=0077
    $|RuntimeDirectory=dockhand-derp-keys
    $|RuntimeDirectoryMode=0700
    $|WorkingDirectory=/run/dockhand-derp-keys
    $|ExecStart=/bin/bash -eo pipefail -c 'optokens get \{profile} --field CERT | base64 -d > cert'
    $|ExecStart=/bin/bash -eo pipefail -c 'optokens get \{profile} --field KEY | base64 -d > key'
    $|ExecStart=/bin/bash -eo pipefail -c 'optokens get \{profile} --field CONFIG | base64 -d > config'
    $|ExecStart=/bin/bash -eo pipefail -c 'openssl x509 -in cert -outform DER | sha256sum | grep -q ^\{r.pin}'
    $|ExecStart=/usr/bin/openssl verify -CAfile cert -verify_ip \{r.public_ip} cert
    $|StandardOutput=null
    $|StandardError=null
    $|
  )
}

///|
fn derp_unit(db : String, r : @core.Route) -> String {
  let verify = if r.access == "verified" { " -verify-clients" } else { "" }
  let ip = r.public_ip
  (
    $|[Unit]
    $|Description=Dockhand DERP for \{db}
    $|Requires=\{KEYS}
    $|Wants=network-online.target
    $|After=\{KEYS} network-online.target tailscaled.service
    $|[Service]
    $|LoadCredential=\{ip}.crt:/run/dockhand-derp-keys/cert
    $|LoadCredential=\{ip}.key:/run/dockhand-derp-keys/key
    $|LoadCredential=config:/run/dockhand-derp-keys/config
    $|ExecStart=/usr/local/bin/derper -a \{r.listen()}:8443 -http-port -1 -stun-port 3478 -certmode manual -certdir %d -hostname \{ip} -c %d/config -home blank\{verify}
    $|DynamicUser=yes
    $|NoNewPrivileges=yes
    $|PrivateTmp=yes
    $|ProtectSystem=strict
    $|ProtectHome=yes
    $|Restart=on-failure
    $|RestartSec=5
    $|[Install]
    $|WantedBy=multi-user.target
    $|
  )
}

///|
async fn derp_check(d : @core.Route) -> Unit {
  guard @fs.can_execute("/usr/local/bin/derper") else { fail("missing derper") }
  if d.access == "verified" {
    guard tailscale_status() is Ok(data) &&
      @json.parse(data) is { "BackendState": "Running", .. } else {
      fail("tailscaled")
    }
  }
  checked("/bin/bash", [
    "-eo",
    "pipefail",
    "-c",
    (
      #|read_field() { optokens get "$profile" --field "$1" | base64 -d; }
      #|profile=dockhand-derp-$1
      #|read_field CERT | openssl x509 -outform DER | sha256sum | grep -q "^$1 "
      #|read_field CERT | openssl x509 -noout -checkend 86400
      #|read_field CERT | openssl x509 -noout -checkip "$2" | grep -q 'does match'
      #|a=$(read_field CERT | openssl x509 -pubkey -noout)
      #|b=$(read_field KEY | openssl pkey -passin pass: -pubout)
      #|test "$a" = "$b"
      #|read_field CONFIG | grep -q PrivateKey
    ),
    "derp",
    d.pin,
    d.public_ip,
  ])
  |> ignore
}

///|
/// Check the live leaf and both listeners. This alone does not establish
/// that a client's traffic used the fallback.
async fn serving_derp(d : @core.Route) -> Bool noraise {
  try {
    let pid = checked("systemctl", [
      "show",
      "-p",
      "MainPID",
      "--value",
      DERP_UNIT,
    ])
    guard pid != "" && pid != "0" else { return false }
    for (proto, port) in [("t", "8443"), ("u", "3478")] {
      if !checked("ss", ["-Hlnp" + proto, "sport = :" + port]).contains(
          "pid=" + pid + ",",
        ) {
        return false
      }
    }
    checked("curl", [
      "--noproxy",
      "*",
      "-kfsS",
      "--max-time",
      "2",
      "https://" + d.listen() + ":8443/derp/probe",
    ])
    |> ignore
    checked("/bin/sh", [
      "-ec",
      (
        #|openssl s_client -connect "$1:8443" </dev/null 2>/dev/null | openssl x509 -outform DER | sha256sum
      ),
      "probe",
      d.listen(),
    ]).has_prefix(d.pin + " ")
  } catch {
    _ => false
  }
}
