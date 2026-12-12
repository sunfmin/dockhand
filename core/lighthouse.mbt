///|
pub fn RelaySite::manual(s : RelaySite) -> String {
  let where_ = match s.provider {
    "lighthouse" =>
      "Check optokens doctor, the tencentcloud fields and tccli. Open Lighthouse in \{s.region} and select \{s.instance}."
    "vmiss" => "Sign in to app.vmiss.com, open Services and select the VPS."
    _ => "Open the provider console and select this instance."
  }
  where_ +
  " Match the public IP. Read the plan's outbound Mbps, traffic used and remaining for the current period, expiry and renewal setting. Inspect inbound rules and the local firewall separately. Do not renew or change access."
}

///|
fn reading(item : Json, key : String) -> Json {
  if item is Object(fields) &&
    fields.get(key) is Some(Number(n, ..)) &&
    n >= 0 &&
    n <= 9007199254740991.0 &&
    n.floor() == n {
    Json::number(n)
  } else {
    "unknown"
  }
}

///|
pub fn RelaySite::capacity(
  s : RelaySite,
  info : Json,
  traffic : Json,
  cursor : String,
) -> Json {
  let packages : Json = if traffic
    is {
      "InstanceTrafficPackageSet": [
        { "InstanceId": String(id), "TrafficPackageSet": Array(rows), .. },
      ],
      ..
    } &&
    id == s.instance &&
    !rows.is_empty() {
    Json::array(
      rows.map(row => {
        let data : Json = {
          "used_bytes": reading(row, "TrafficUsed"),
          "total_bytes": reading(row, "TrafficPackageTotal"),
          "remaining_bytes": reading(row, "TrafficPackageRemaining"),
          "overflow_bytes": reading(row, "TrafficOverflow"),
          "start": if row is { "StartTime": String(t), .. } {
            Json::string(t)
          } else {
            "unknown"
          },
          "end": if row is { "EndTime": String(t), .. } {
            Json::string(t)
          } else {
            "unknown"
          },
        }
        data
      }),
    )
  } else {
    "unknown"
  }
  {
    "relay_host": "capacity",
    "provider": Json::string(s.provider),
    "traffic": packages,
    "expires": if info is { "ExpiredTime": String(t), .. } && t != "" {
      Json::string(t)
    } else {
      "unknown"
    },
    "renewal": if info is { "RenewFlag": String(flag), .. } {
      Json::string(flag)
    } else {
      "unknown"
    },
    "bandwidth_mbps": if info is { "InternetAccessible": net, .. } {
      reading(net, "InternetMaxBandwidthOut")
    } else {
      "unknown"
    },
    "manual": Json::string(s.manual()),
    "cursor": Json::string(cursor),
  }
}

///|
fn covers(
  lo : Int32,
  hi : Int32,
  p : Int32,
) -> Bool where {
  proof_ensure: result => {
    result == (1 <= lo && lo <= p && p <= hi && hi <= 65535)
  },
} {
  lo >= 1 && lo <= p && p <= hi && hi <= 65535
}

///|
fn includes_port(ports : String, port : Int32) -> Bool? {
  if ports == "ALL" {
    return Some(true)
  }
  let mut found = false
  for part in ports.split(",") {
    let (lo, hi) = match part.split("-").collect() {
      [a] => {
        let n = decimal(a.to_owned())
        (n, n)
      }
      [a, b] => (decimal(a.to_owned()), decimal(b.to_owned()))
      _ => return None
    }
    if !covers(lo, hi, lo) {
      return None
    }
    found = found || covers(lo, hi, port)
  }
  Some(found)
}

///|
/// Require the entire snapshot. Never widen a narrower source, rely on
/// rule order, or overlook a deny after an apparent match.
pub fn HostOp::firewall(h : HostOp, data : Json) -> (String, Int32) {
  let unknown = ("unknown", 0)
  guard data
    is {
      "TotalCount": Number(count, ..),
      "FirewallRuleSet": Array(rows),
      "FirewallVersion": Number(v, ..),
      ..
    } &&
    rows.length().to_double() == count &&
    v >= 0 &&
    v < 2147483647 &&
    v.floor() == v else {
    return unknown
  }
  let mut result = "missing"
  for row in rows {
    if row is { "Protocol": "TCP" | "ICMP" | "ICMPv6", .. } {
      continue
    }
    guard row
      is {
        "Protocol": String(proto),
        "Port": String(ports),
        "Action": String(action),
        "CidrBlock": String(source),
        ..
      } &&
      proto is ("UDP" | "ALL") else {
      return unknown
    }
    if proto == "UDP" {
      guard includes_port(ports, decimal(h.port)) is Some(hit) else {
        return unknown
      }
      if !hit {
        continue
      }
    }
    if action != "ACCEPT" || (source != h.source && source != "0.0.0.0/0") {
      return ("conflict", v.to_int())
    }
    result = "present"
  }
  (result, v.to_int())
}
