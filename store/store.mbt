// tide-cli skeleton 25, 5ff70b32684a604d: tide-cli upgrade rewrites this file while the hash matches the rest of it; delete this line to keep your edits.

///|
/// How long the changes are kept, by default: 30 days, in seconds. The
/// store's config holds the value it prunes by.
pub const RETENTION : Int32 = 2592000

///|
/// The cursor `changes --since` reads after: `since` read as a cursor a
/// store handed out, -1 with no `since` (every change kept), and `since`
/// itself when it is not one, which the store refuses `NotACursor`.
pub fn after(since : String?) -> Result[Int64, String] {
  guard since is Some(since) else { return Ok(-1L) }
  if since.length() == 0 || since.length() > 18 {
    return Err(since)
  }
  let mut n = 0L
  for c in since {
    guard c is ('0'..<='9') else { return Err(since) }
    n = n * 10L + (c.to_int() - '0'.to_int()).to_int64()
  }
  Ok(n)
}

///|
/// Whether every change after the cursor `after` is still kept, the store
/// having pruned through `pruned`: `after` negative reads every change kept.
/// One that is not is refused `Expired`.
pub fn kept(after : Int64, pruned~ : Int64) -> Bool {
  after < 0L || after >= pruned
}

///|
/// A row of `changes`, as JSON: `{cursor, at, kind, id, from, to}`, the
/// cursor as text, `from` and `to` the JSON they hold, `null` where none.
pub fn change(
  cursor~ : Int64,
  at~ : String,
  kind~ : String,
  id~ : String,
  from~ : String?,
  to~ : String?,
) -> Json raise {
  let json = (text : String?) => {
    match text {
      Some(text) => @json.parse(text)
      None => Json::null()
    }
  }
  {
    "cursor": Json::string(cursor.to_string()),
    "at": Json::string(at),
    "kind": Json::string(kind),
    "id": Json::string(id),
    "from": json(from),
    "to": json(to),
  }
}
