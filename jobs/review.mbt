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
