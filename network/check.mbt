///|
/// Never declare a missing mapping after an incomplete enumeration.
fn missing_mapping(
  complete : Bool,
  matched : Bool,
) -> Bool where {
  proof_ensure: result => result == (complete && !matched),
} {
  complete && !matched
}

///|
fn valid_port(
  p : Int32,
) -> Bool where {
  proof_ensure: result => result == (p >= 1 && p <= 65535),
} {
  p > 0 && p < 65536
}

///|
fn valid_host(h : Host) -> Bool {
  for p in [h.endpoint, h.relay_port] {
    if p is Some(n) && !valid_port(n) {
      return false
    }
  }
  for n in [h.tx_bytes, h.rx_bytes, h.original_bytes, h.reply_bytes] {
    if n is Some(v) && !valid_count(v) {
      return false
    }
  }
  for ports in [Some(h.advertised), h.system_udp, h.rex_udp, h.translated_ports] {
    if ports is Some(ps) && !ps.all(valid_port) {
      return false
    }
  }
  h.side is ("a" | "b") &&
  valid_count(h.start_ms) &&
  valid_count(h.end_ms) &&
  h.start_ms <= h.end_ms &&
  h.peer is ("online" | "offline" | "unknown" | "ambiguous" | "visible") &&
  h.tailscale
  is ("logged_out"
  | "running"
  | "unavailable"
  | "invalid"
  | "denied"
  | "timeout") &&
  h.rex
  is ("inactive"
  | "running"
  | "unknown"
  | "unavailable"
  | "invalid"
  | "denied"
  | "timeout") &&
  h.mappings
  .unwrap_or([])
  .all(m => valid_port(m.external) && valid_port(m.internal)) &&
  h.connections.unwrap_or(0) >= 0
}

///|
/// Doctor and diagnosis share the same local findings. Without a peer
/// selector there is no visibility check.
pub fn findings(h : Host, check_peer~ : Bool) -> Array[@core.Finding] {
  let out = []
  fn add(finding, fix) {
    out.push(@core.Finding::{ finding: "\{h.side} \{finding}", fix, })
  }
  if h.tailscale != "running" {
    add(
      "tailscale \{h.tailscale}",
      "Check tailscale status --json locally and verify daemon access.",
    )
  } else if check_peer && h.peer != "online" {
    add(
      "tailscale peer \{h.peer}",
      "Verify peer membership and retry network diagnose with a unique node ID.",
    )
  }
  if h.rex != "running" {
    add(
      "rex embedded node \{h.rex}",
      "Check rex --autostart=false server status --json and its tailscale state.",
    )
  }
  if h.mappings is None {
    add(
      "UDP mappings unknown", "Check upnpc -l locally for a complete IGD listing.",
    )
  }
  for (node, ports) in [("system", h.system_udp), ("rex", h.rex_udp)] {
    guard ports is Some(ps) else {
      add(
        "\{node} UDP sockets unknown",
        "Check lsof -nP -iUDP with permission to inspect the owning process.",
      )
      continue
    }
    let maps = h.mappings.unwrap_or([])
    for p in ps {
      if missing_mapping(h.mappings is Some(_), maps.any(m => m.internal == p)) {
        add(
          "\{node} UDP \{p} has no local UPnP mapping",
          "Compare the gateway lease target with UDP \{p} on this host. Check IPv6 separately.",
        )
      }
    }
    if node == "system" &&
      !h.advertised.is_empty() &&
      !h.advertised.any(p => {
        ps.contains(p) ||
        maps.any(m => m.external == p && ps.contains(m.internal))
      }) {
      add(
        "possible system UDP port drift", "Compare Self.Addrs, lsof -nP -iUDP and upnpc -l for NAT translation.",
      )
    }
  }
  if h.relay_port is Some(p) {
    if h.forwarding != Some(true) {
      add(
        "IPv4 forwarding disabled or unknown", "Check sysctl -n net.ipv4.ip_forward on the relay.",
      )
    }
    if h.connections is None ||
      h.original_bytes is None ||
      h.reply_bytes is None {
      add(
        "UDP \{p} accounting unknown",
        "Check conntrack -L -p udp --dport \{p} and counter availability.",
      )
    } else if h.original_bytes == Some(0.0) || h.reply_bytes == Some(0.0) {
      add(
        "UDP \{p} lacks two-way traffic",
        "Compare original and reply counters during an authorized transfer.",
      )
    }
  }
  out
}

///|
/// Compare bindings from different intervals on the same authorized host.
/// Ignore order, inaccessible snapshots and partial overlaps.
fn drift(before : Host, after : Host, issues : Array[@core.Finding]) -> Unit {
  if before.end_ms > after.start_ms {
    return
  }
  for
    (node, old, now) in [
      ("system", before.system_udp, after.system_udp),
      ("rex", before.rex_udp, after.rex_udp),
    ] {
    if old is Some(a) &&
      now is Some(b) &&
      !a.is_empty() &&
      !b.is_empty() &&
      !a.any(p => b.contains(p)) {
      issues.push({
        finding: "\{after.side} \{node} UDP port drift at \{after.start_ms.to_int64()} ms",
        fix: "Compare both listener sets with the current UPnP and relay targets before retesting.",
      })
    }
  }
}
