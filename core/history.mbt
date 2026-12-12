///|
/// Both windows must fit exactly in JSON millisecond timestamps.
fn valid_range(
  start : Int64,
  stop : Int64,
) -> Bool where {
  proof_ensure: result => {
    result == (0L <= start && start < stop && stop <= 9007199254740991L)
  },
} {
  start >= 0L && start < stop && stop <= 9007199254740991L
}

///|
/// A half-open UTC window. Compare starts a second window of equal length.
#derive(Eq, Debug)
pub(all) struct History {
  node : String
  path : String
  view : String
  from_ms : Int64
  to_ms : Int64
  compare_ms : Int64?
}

///|
fn History::valid(self : History) -> Bool {
  let hourly = self.view == "hourly"
  fn aligned(t) {
    !hourly || t % 3600000L == 0L
  }
  valid_range(self.from_ms, self.to_ms) &&
  aligned(self.from_ms) &&
  aligned(self.to_ms) &&
  self.compare_ms.map_or(true, c => {
    aligned(c) &&
    c >= 0L &&
    c <= 9007199254740991L - (self.to_ms - self.from_ms)
  }) &&
  (self.node is ("all" | "local") || valid_host(self.node)) &&
  self.path is ("all" | "direct" | "derp" | "relay" | "unknown" | "none") &&
  self.view is ("raw" | "hourly" | "events")
}

///|
/// Fixed TCP payload budget per reviewed attempt, excluding protocol overhead.
pub const TRANSFER_BYTES : Int32 = 1048576

///|
/// Maximum age of an entry check or a directional baseline in a plan.
pub const FRESH_MS : Int32 = 300000

///|
/// Window for attributed RTT and loss when ordering relay entries.
pub const QUALITY_MS : Int32 = 1800000
