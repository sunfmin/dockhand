///|
pub let user_verbs : ReadOnlyArray[(String, String)] = [
  ("add", "Reserve a new standard account and start private Rex."),
  ("inspect", "Read the reservation, login state and active work."),
  ("suspend", "Close login on an idle account."),
  ("resume", "Reopen login and start private Rex."),
  ("remove", "Retire a suspended identity and keep the home."),
]

///|
#derive(Eq, Debug)
pub(all) struct AccountCommand {
  verb : String
  name : String
  port_base : Int32?
  keep_home : Bool
  dry_run : Bool
  confirm : String?
}

///|
pub fn valid_base(
  base : Int32,
) -> Bool where {
  proof_ensure: result => {
    result == (base >= 30000 && base <= 49000 && base % 100 == 0)
  },
} {
  base >= 30000 && base <= 49000 && base % 100 == 0
}

///|
fn AccountCommand::invalid(c : AccountCommand) -> Answer? {
  let name = c.name
  if name.length() < 2 ||
    name.length() > 32 ||
    !(name[0] is ('a'..<='z')) ||
    !name.iter().all(ch => ch is ('a'..<='z' | '0'..<='9' | '_' | '-')) ||
    !identifier(name) ||
    name
    is ("root"
    | "brewadmin"
    | "admin"
    | "local"
    | "guest"
    | "nobody"
    | "daemon") ||
    !user_verbs.iter().any(v => v.0 == c.verb) ||
    (c.port_base is Some(base) && (c.verb != "add" || !valid_base(base))) ||
    (c.confirm is Some(id) && (c.dry_run || !identifier(id))) ||
    (c.verb == "inspect" && (c.dry_run || c.confirm is Some(_))) ||
    c.keep_home != (c.verb == "remove") {
    return Some(
      Answer::refuse(
        Usage,
        "Invalid account, range or review options.",
        "Run dockhand user --help. Only remove takes and requires --keep-home. Only add takes --port-base.",
      ),
    )
  }
  None
}

///|
pub fn AccountCommand::line(c : AccountCommand) -> String {
  "dockhand user " +
  c.verb +
  " " +
  c.name +
  (if c.port_base is Some(base) { " --port-base \{base}" } else { "" }) +
  (if c.keep_home { " --keep-home" } else { "" })
}

///|
pub fn AccountCommand::target(
  c : AccountCommand,
  state : String,
  pending : String,
) -> String? {
  if pending != "" && c.verb != pending {
    return None
  }
  match (c.verb, state) {
    ("add", "absent" | "active") | ("resume", "suspended" | "active") =>
      Some("active")
    ("suspend", "active" | "suspended") => Some("suspended")
    ("remove", "suspended" | "removed") => Some("removed")
    _ => None
  }
}

///|
pub fn AccountCommand::recovery(
  c : AccountCommand,
  fields : Map[String, Json],
) -> Unit {
  let prefix = "dockhand user "
  match c.verb {
    "resume" | "suspend" => {
      let inverse = if c.verb == "resume" { "suspend" } else { "resume" }
      fields["undo"] = Json::string(prefix + inverse + " " + c.name)
    }
    _ => {
      fields["undo"] = Json::null()
      fields["irreversible"] = if c.verb == "add" {
        "Retirement preserves the home and UID reservation. Drain work and review suspension first."
      } else {
        "The directory identity cannot be restored. Its home remains private and reserved."
      }
    }
  }
}
