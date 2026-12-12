///|
/// Direct physical traffic contradicts a complete detour in the same
/// sample. A partial match cannot settle either claim.
fn verdict(
  first : Bool,
  second : Bool,
  direct : Bool,
) -> Vpn where {
  proof_ensure: result => {
    match result {
      Detour => first && second && !direct
      Bypass => direct && !first && !second
      Suspected => !direct && ((first && !second) || (!first && second))
      Conflicting => direct && (first || second)
      Unknown => !direct && !first && !second
    }
  },
} {
  if direct {
    if first || second {
      Conflicting
    } else {
      Bypass
    }
  } else if first && second {
    Detour
  } else if first || second {
    Suspected
  } else {
    Unknown
  }
}

///|
/// Match directed legs against all three distinct sockets, ignoring
/// idle counters and traffic to unrelated destinations.
fn physical_route(flow : Flow, via : String, rows : Array[Sample]) -> Vpn {
  let a = flow.from.socket
  let b = flow.to.socket
  guard via != "" && a != b && via != a && via != b else { return Unknown }
  let mut first = false
  let mut second = false
  let mut direct = false
  for row in rows {
    if row.reading is Leg(from~, to~, bytes~) && bytes > 0L {
      first = first || (from == a && to == via)
      second = second || (from == via && to == b)
      direct = direct || (from == a && to == b)
    }
  }
  verdict(first, second, direct)
}
