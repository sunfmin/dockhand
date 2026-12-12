///|
/// A nonempty half-open interval on the caller's common millisecond clock.
#derive(Eq, Debug, Hash, Compare)
pub struct Window {
  start_ms : Int64
  end_ms : Int64
}

///|
/// Reject negative or reversed timestamps and zero-duration rate samples.
pub fn Window::new(
  start_ms : Int64,
  end_ms : Int64,
) -> Window? where {
  proof_ensure: result => {
    match result {
      Some(w) =>
        w.start_ms == start_ms &&
        w.end_ms == end_ms &&
        0L <= w.start_ms &&
        w.start_ms < w.end_ms
      None => start_ms < 0L || end_ms <= start_ms
    }
  },
} {
  if start_ms >= 0L && start_ms < end_ms {
    Some({ start_ms, end_ms, })
  } else {
    None
  }
}
