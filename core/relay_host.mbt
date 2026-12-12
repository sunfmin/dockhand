///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RelaySite {
  provider : String
  public_ip : String
  peer : String
  instance : String
  region : String
}

///|
#derive(Eq, Debug)
pub(all) struct HostOp {
  verb : String
  site : RelaySite
  port : String
  source : String
  evidence : String?
  confirm : String?
  dry_run : Bool
}

///|
pub let host_verbs : ReadOnlyArray[(String, String)] = [
  ("init", "Record local onboarding intent."),
  ("check", "Resume from current installation, identity and listener evidence."),
  ("capacity", "Query the instance and its traffic packages."),
  (
    "firewall", "Review one additive Lighthouse UDP rule for a managed listener.",
  ),
  ("replace", "Check a candidate listener against a recent two-way trial."),
  ("retire", "Review detaching the local onboarding record after draining."),
]

///|
fn HostOp::valid(h : HostOp) -> Bool {
  let s = h.site
  let review = h.dry_run || h.confirm is Some(_)
  if h.confirm is Some(id) && (h.dry_run || !identifier(id)) {
    return false
  }
  let cloud = s.instance != "" || s.region != ""
  if h.verb == "init" {
    guard h.port == "" &&
      h.source == "" &&
      h.evidence is None &&
      address(s.public_ip, false) &&
      identifier(s.peer) else {
      return false
    }
    return match s.provider {
      "lighthouse" =>
        s.instance.has_prefix("lhins-") &&
        s.instance.length() > 6 &&
        [s.instance, s.region].all(v => {
          identifier(v) &&
          v.iter().all(c => c is ('a'..<='z' | '0'..<='9' | '-'))
        })
      "vmiss" | "manual" => !cloud
      _ => false
    }
  }
  guard !cloud && s.peer == "" && s.provider == "" && s.public_ip == "" else {
    return false
  }
  let listener = port_allowed(decimal(h.port), true)
  if h.verb == "firewall" {
    return listener &&
      h.evidence is None &&
      (
        h.source == "0.0.0.0/0" ||
        (
          h.source.split("/").collect() is [ip, "32"] &&
          address(ip.to_owned(), false)
        )
      )
  }
  guard h.source == "" else { return false }
  if h.verb == "replace" {
    return !review && listener && h.evidence is Some(_)
  }
  h.port == "" &&
  h.evidence is None &&
  (h.verb == "retire" || (!review && h.verb is ("check" | "capacity")))
}

///|
pub fn RelaySite::init_line(s : RelaySite) -> String {
  let base = "dockhand relay-host init --provider \{s.provider} --public \{s.public_ip} --peer \{s.peer}"
  if s.instance == "" {
    base
  } else {
    base + " --region \{s.region} --instance \{s.instance}"
  }
}

///|
/// Tags are omitted on personal nodes. A shared or tagged peer cannot
/// stand in for the operator's other personal device.
pub fn RelaySite::identity(
  s : RelaySite,
  status : Json,
  prefs : Json,
) -> String {
  if status is { "BackendState": "NeedsLogin" | "NoState", .. } {
    return "login_required"
  }
  if status is { "BackendState": "NeedsMachineAuth", .. } {
    return "approval_required"
  }
  guard status
    is { "BackendState": "Running", "Self": self, "Peer": Object(peers), .. } &&
    self is { "ID": String(id), "UserID": Number(user, ..), "Online": True, .. } &&
    id != "" &&
    id != s.peer &&
    user > 0 &&
    user <= 9007199254740991.0 &&
    user.floor() == user else {
    return "unverified"
  }
  fn personal(node : Json) {
    node is Object(fields) &&
    fields.get("Tags") is (None | Some(Null | [])) &&
    fields.get("AltSharerUserID") is (None | Some(0))
  }
  let matches = peers
    .values()
    .filter(p => p is { "ID": String(key), .. } && key == s.peer)
    .collect()
  guard personal(self) &&
    matches is [peer] &&
    personal(peer) &&
    peer is { "UserID": Number(other, ..), .. } &&
    user == other else {
    return "unverified"
  }
  guard prefs
    is {
      "RouteAll": False,
      "CorpDNS": False,
      "RunSSH": False,
      "AdvertiseRoutes": Null
      | [],
      "AdvertiseTags": Null
      | [],
      "ExitNodeID": "",
      "ExitNodeIP": "",
      ..
    } &&
    prefs is Object(fields) &&
    fields.get("AutoExitNode") is (None | Some("")) else {
    return "review_preferences"
  }
  "verified"
}
