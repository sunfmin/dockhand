///|
/// Both the envelope and the authenticated plaintext carry this format.
pub const BACKUP_VERSION : Int32 = 1

///|
/// Only this projection can travel. Counters stay decimal strings so a
/// reader with JSON doubles cannot silently lose a revision.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct Snapshot {
  kind : String
  version : Int32
  schema : Int32
  duties : String
  revision : Int64
  cursor : Int64
}

///|
/// An authenticated snapshot may still require a newer schema.
pub fn supported_schema(
  schema : Int32,
  latest : Int32,
) -> Bool where {
  proof_ensure: result => result == (schema >= 2 && schema <= latest),
} {
  schema >= 2 && schema <= latest
}

///|
/// Reject unknown fields and noncanonical values even from a key holder.
pub fn snapshot_of(data : Json) -> Result[Snapshot, Answer] {
  let fix = "Run dockhand verify with an intact backup from a compatible release."
  let snapshot : Snapshot = @json.from_json(data) catch {
    _ => return Err(Answer::refuse(BadInput, "Invalid backup contents.", fix))
  }
  if snapshot.kind != "dockhand.backup" {
    return Err(Answer::refuse(UnknownKind, "Expected a Dockhand backup.", fix))
  }
  if snapshot.version != BACKUP_VERSION ||
    !supported_schema(snapshot.schema, migrations.length()) {
    return Err(
      Answer::refuse(
        UnknownVersion,
        "Incompatible backup format or schema.",
        "Upgrade Dockhand or supply a supported backup.",
      ),
    )
  }
  if data != ToJson::to_json(snapshot) ||
    canonical(snapshot.duties) != snapshot.duties ||
    snapshot.revision < 0L ||
    snapshot.cursor < 0L ||
    (snapshot.duties != "" && snapshot.revision == 0L) {
    return Err(Answer::refuse(BadInput, "Invalid backup contents.", fix))
  }
  Ok(snapshot)
}

///|
/// Check the outer format before requesting a key.
pub fn sealed_token(data : Json) -> Result[String, Answer] {
  let fix = "Use the complete JSON from dockhand backup."
  guard data is Object(fields) &&
    fields.get("kind") is Some(String("dockhand.backup")) else {
    return Err(Answer::refuse(UnknownKind, "Expected a Dockhand backup.", fix))
  }
  if fields.get("version") != Some(ToJson::to_json(BACKUP_VERSION)) {
    return Err(
      Answer::refuse(
        UnknownVersion,
        "Unsupported backup version.",
        "Upgrade Dockhand or supply a supported backup.",
      ),
    )
  }
  guard fields.get("sealed") is Some(String(token)) else {
    return Err(Answer::refuse(BadInput, "Missing encrypted snapshot.", fix))
  }
  if fields.length() != 3 {
    return Err(Answer::refuse(UnknownField, "Unexpected backup fields.", fix))
  }
  Ok(token)
}
