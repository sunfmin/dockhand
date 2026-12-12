///|
/// A job in the caller's transaction, for a plan or a verified update.
/// Include the runner and lease so losing another run invalidates review.
pub fn snapshot(tx : @db.Tx, id : String) -> (State, String) raise {
  let rows = tx.query(
    "SELECT \{columns},coalesce(runner,0),coalesce(lease_until,0) FROM jobs WHERE id=?",
    [Int64(key(id))],
  )
  guard rows is [row] else { raise NoJob(id) }
  let state = state_of(row)
  (state, "\{state.status} runner \{row.int64(5)} lease \{row.int64(6)}")
}

///|
pub fn would_change(state : State, restart : Bool) -> Bool {
  if restart {
    state.status == "lost"
  } else {
    state.status is ("queued" | "running" | "lost")
  }
}

///|
/// The generated cancel/requeue wrappers start their own transactions.
/// Use the state read under the review lock and verify before commit.
pub fn transition(tx : @db.Tx, state : State, restart : Bool) -> State raise {
  if !would_change(state, restart) {
    return state
  }
  let target = if restart { "queued" } else { "canceled" }
  tx.execute(
    "UPDATE jobs SET status=?, runner=CASE WHEN ?='queued' THEN NULL ELSE runner END WHERE id=?",
    [Text(target), Text(target), Text(state.id)],
  )
  let (after, _) = snapshot(tx, state.id)
  if after.status != target {
    fail("job transition failed")
  }
  tx.change(
    kind="job",
    id=state.id,
    from=Some(Json::string(state.status)),
    to=Some(Json::string(target)),
  )
  after
}
