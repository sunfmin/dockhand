///|
/// Project a closed set of fields. Even a rejected request may contain
/// secrets in arbitrary arguments. Never serialize raw input or answers.
fn summary(request : @core.Request, plan : String?) -> Map[String, Json] {
  let words = named(request).split(" ").collect()
  let fields : Map[String, Json] = {
    "command": Json::string(words[0].to_owned()),
  }
  if words.length() > 1 {
    fields["verb"] = Json::string(words[1].to_owned())
  }
  if plan is Some(plan_id) {
    fields["plan_id"] = Json::string(plan_id)
  }
  if @core.validate(request) is None {
    match request {
      Migrate(c) => fields["object"] = Json::string(c.name)
      Dev(c) => fields["object"] = Json::string(c.name)
      Account(c) => fields["object"] = Json::string(c.name)
      Manage(change) => {
        fields["object"] = Json::string(change.host)
        fields["reason"] = Json::string(change.reason)
      }
      Operator(Issue(operator~, ..) | Revoke(operator~, ..)) =>
        fields["object"] = Json::string(operator)
      _ => ()
    }
  }
  fields
}

///|
fn effect_of(
  target : String,
  before : String,
  after : String,
  undo : String,
) -> Json {
  {
    "object": Json::string(target),
    "before": Json::string(before),
    "after": Json::string(after),
    "undo": Json::string(undo),
  }
}

///|
/// Commit evidence together with the write. A failed append aborts it.
fn record(
  tx : @db.Tx,
  caller : @core.Caller,
  request : @core.Request,
  effect : Json,
) -> Unit raise {
  let fields = summary(request, None)
  fields["reason"] = Json::string(named(request))
  fields["verification"] = "read back"
  if caller is Operator(role~, grant~, ..) {
    fields["actor_role"] = ToJson::to_json(role)
    if grant.peer != "" {
      fields["peer"] = Json::string(grant.peer)
    }
  }
  if request is Operator(Issue(role~, grant~, ..)) {
    fields["assigned_role"] = ToJson::to_json(role)
    fields["host"] = Json::string(grant.host)
    fields["duties"] = Json::string(@core.canonical(grant.duties))
  }
  if effect is Object(values) {
    for key, value in values {
      fields[key] = value
    }
  }
  tx.execute(
    "INSERT INTO audit(at,who,request,outcome) VALUES(?,?,?,'answered')",
    [
      Int64(@operators.now()),
      Text(caller.who()),
      Text(Json::object(fields).stringify()),
    ],
  )
}
