///|
/// Stable scope of one credential. An empty peer permits loopback alone.
#derive(Eq, Debug)
pub(all) struct Grant {
  host : String
  duties : String
  peer : String
}

///|
pub let unscoped : Grant = { host: "", duties: "", peer: "", }

///|
fn valid_host(host : String) -> Bool {
  let parts = host.split("/").collect()
  parts.length() == 2 && parts.all(p => identifier(p.to_owned()))
}

///|
/// A set has one spelling in plans and in the change log.
pub fn canonical(duties : String) -> String {
  let names = duties.split(",").collect()
  let ordered = ["dev", "relay", "proxy", "rex"].filter(name => {
    names.contains(name[:])
  })
  if names.length() == ordered.length() {
    ordered.join(",")
  } else {
    ""
  }
}

///|
fn Grant::valid(self : Grant, role : Role) -> Bool {
  if self.peer != "" && !valid_host(self.peer) {
    return false
  }
  match role {
    Admin => valid_host(self.host) && canonical(self.duties) != ""
    User =>
      valid_host(self.host) &&
      canonical(self.duties) is ("dev" | "rex" | "dev,rex")
    _ => self.host == "" && self.duties == ""
  }
}

///|
/// The caller must control removed duties as well as added ones.
pub fn Grant::covers(self : Grant, duties : String) -> Bool {
  let allowed = self.duties.split(",").collect()
  duties == "" || duties.split(",").all(d => allowed.contains(d))
}

///|
/// An empty set is unenrollment. Revision is explicit on an undo.
#derive(Eq, Debug)
pub(all) struct Change {
  host : String
  duties : String
  reason : String
  revision : String?
  confirm : String?
  dry_run : Bool
}

///|
fn Change::invalid(self : Change) -> Answer? {
  if (
      self.revision is Some(v) &&
      (v == "" || !v.iter().all(c => c is ('0'..<='9')))
    ) ||
    !valid_host(self.host) ||
    (self.duties != "" && canonical(self.duties) == "") ||
    !(self.reason is ("setup" | "maintenance" | "retire" | "rollback")) ||
    (self.confirm is Some(_) && (self.dry_run || self.revision is Some(_))) {
    Some(
      Answer::usage(
        "Check the host, duty set, reason and confirmation options in dockhand enroll --help.",
      ),
    )
  } else {
    None
  }
}

///|
/// Generated command lines contain validated identifiers and fixed choices.
pub fn Change::line(self : Change) -> String {
  let action = if self.duties == "" {
    "unenroll \{self.host}"
  } else {
    "enroll \{self.host} --duties \{self.duties}"
  }
  let condition = match self.revision {
    Some(v) => " --if-revision \{v}"
    None => ""
  }
  "\{binary} \{action} --reason \{self.reason}\{condition}"
}
