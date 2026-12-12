///|
/// A stable node ID scoped to its tailnet. Co-resident nodes stay separate.
#derive(Eq, Debug)
pub(all) enum Node {
  System(String)
  Rex(String)
}

///|
/// One side of the monitored transport. socket identifies the endpoint
/// (including port) on the observed segment, e.g. the UDP forwarder.
#derive(Eq, Debug)
pub(all) struct Endpoint {
  node : Node
  socket : String
}

///|
/// The ordered pair is the direction. Attribute RTT to the initiator.
#derive(Eq, Debug)
pub(all) struct Flow {
  from : Endpoint
  to : Endpoint
}

///|
/// The overlay transport. The physical route to its endpoint is independent.
#derive(Eq, Debug)
pub(all) enum Path {
  Direct
  UdpForward(String)
  Derp(String)
}

///|
/// One reading over a complete sampling interval. Byte counts are positive
/// deltas attributed to application traffic. Leave mixed counters as hints.
#derive(Eq, Debug)
pub(all) enum Reading {
  /// Advertisements, NAT flow starts, conntrack state or unattributed bytes.
  Candidate(Path)
  /// One Tailscale attempt. None means no reply.
  Probe(Path, rtt_ms~ : Int32?)
  /// One application attempt. None means failure, including error responses.
  Request(rtt_ms~ : Int32?)
  /// Delivered application bytes over the interval.
  Transfer(Int64)
  /// Payload measured on this transport, independent of request outcome.
  Payload(Path, bytes~ : Int64)
  /// Physical traffic identified at both ends of one leg.
  Leg(from~ : String, to~ : String, bytes~ : Int64)
  Denied
}

///|
/// Use a common id across all views of the same event, including any
/// overlapping labels. Independent attempts need distinct ids, even when
/// simultaneous. Align deltas to the same window to correlate physical legs.
#derive(Eq, Debug)
pub(all) struct Sample {
  flow : Flow
  window : Window
  id : String
  source : String
  reading : Reading
}

///|
/// Evidence for the specified VPN in this direction and interval.
#derive(Eq, Debug)
pub(all) enum Vpn {
  Unknown
  Suspected
  Detour
  Bypass
  Conflicting
}

///|
/// One sampling interval of an event. The basis retains weaker observations and their provenance.
/// No actual path means there was no unambiguous payload observation.
#derive(Eq, Debug)
pub struct Event {
  window : Window
  id : String
  actual : Path?
  vpn : Vpn
  basis : FixedArray[Sample]
}

///|
/// Successful measurements in the unit named by the report field.
/// Empty series have neither a median nor a nearest-rank 95th percentile.
#derive(Eq, Debug)
pub struct Distribution {
  count : Int32
  median : Double?
  p95 : Double?
}

///|
/// Metrics over the requested window. Lost probes use probes_sent as
/// denominator. A failed request contributes no latency or packet loss.
/// Events are ordered by start time. Out-of-window rows are counted apart.
#derive(Eq, Debug)
pub struct Report {
  flow : Flow
  window : Window
  vpn_endpoint : String
  events : FixedArray[Event]
  outside : Int32
  /// Rows missing an event id, source or endpoint cannot be attributed.
  unidentified : Int32
  probes_sent : Int32
  probes_lost : Int32
  probe_ms : Distribution
  failed_requests : Int32
  request_ms : Distribution
  bytes_per_second : Distribution
}
