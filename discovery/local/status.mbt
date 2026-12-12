///|
/// Read the current local Tailscale observer once, within timeout_ms.
/// Assign each independent observer a distinct source label. Failed
/// attempts have an empty view with a reason and a sampling time.
pub async fn collect(source~ : String, timeout_ms~ : Int32) -> @discovery.View {
  let at_ms = @env.now().reinterpret_as_int64()
  let ran = @async.with_timeout_opt(timeout_ms, () => {
    @process.run(
      "tailscale",
      ["status", "--json"],
      stdin=Empty,
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
  }) catch {
    @os_error.OsError(AccessDenied, ..) =>
      return @discovery.View::unavailable(source~, at_ms~, denied=true)
    err => {
      if @async.is_being_cancelled() {
        raise err
      }
      None
    }
  }
  guard ran is Some(result) else {
    return @discovery.View::unavailable(source~, at_ms~, denied=false)
  }
  @discovery.status(
    source~,
    at_ms~,
    exit_code=result.exit_code,
    stdout=result.stdout_text() catch { _ => "" },
    stderr=result.stderr_text() catch { _ => "" },
  )
}
