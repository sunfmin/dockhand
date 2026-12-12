///|
/// Inspect the same job names that inhibit renewal, without contacting a
/// router, opening an old schema for migration or loading any agent.
async fn legacy_check(db : String, version : String) -> @core.Answer {
  let platform = inspect_local("uname", ["-s"])
  let os = match platform {
    Ok(text) => text.trim().to_owned()
    _ => ""
  }
  let probe = renewal_probe +
    "\n" +
    (
      #|jobs = {}
      #|for name in ('rex','tailscale'):
      #|    try:
      #|        jobs[name] = legacy(sys.argv[1]=='Darwin',name=='rex')
      #|    except Exception:
      #|        jobs[name] = None
      #|print(json.dumps(jobs))
    )
  let fields : Map[String, Json] = {
    "legacy": @core.replacements(version),
    "retire": false,
    "renewers": { "rex": Json::null(), "tailscale": Json::null() },
    "relay_units": Json::null(),
    "intent": Json::null(),
  }
  if os is ("Darwin" | "Linux") {
    fields["versions"] = versions(version, os == "Darwin")
    if inspect_local("python3", ["-I", "-S", "-c", probe, os]) is Ok(raw) &&
      (@json.parse(raw) catch { _ => Json::null() }) is Object(jobs) {
      fields["renewers"] = Json::object(jobs)
    }
    if os == "Linux" {
      fields["relay_units"] = Json::object(legacy())
    }
  }
  if @db.open_current(db, known=@core.migrations.length()) is Some(s) {
    defer s.close()
    fields["intent"] = s.read(tx => {
      let intent : Map[String, Json] = {
        "cursor": Json::string(tx.cursor()),
        "scheduler_build": Json::string(installed(tx).build),
      }
      for node in ["rex", "tailscale"] {
        let old = lease(tx, node)
        intent[node] = {
          "imported": old.imported,
          "port": ToJson::to_json(old.port),
          "revision": ToJson::to_json(old.revision),
        }
      }
      Json::object(intent)
    })
  }
  report(Json::object(fields))
}
