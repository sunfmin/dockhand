///|
/// The local programs needed for network inspection and operator access.
/// No account details are returned.
let dependencies : ReadOnlyArray[String] = ["tailscale", "rex", "optokens"]

///|
/// Resolve an executable on the machine running handle. Ignore directories
/// and inaccessible candidates just as a PATH search would.
async fn executable(name : String) -> String? {
  let path = @env.get_env_vars().get("PATH").unwrap_or("")
  for dir in path.split(":") {
    if dir == "" {
      continue
    }
    let file = "\{dir}/\{name}"
    if (try @fs.can_execute(file) && @fs.kind(file) == Regular catch {
        _ => false
      }) {
      return Some(file)
    }
  }
  None
}

///|
/// A local dependency that needs attention, with a read-only verification.
fn missing(name : String) -> @core.Finding {
  {
    finding: "\{name} is missing or unusable",
    fix: "Install \{name} on this machine, put it on PATH and run \{name} --help.",
  }
}

///|
/// Read local network health without opening the store.
async fn doctor() -> @core.Answer {
  let findings = []
  for name in dependencies {
    if executable(name) is None {
      findings.push(missing(name))
    }
  }
  if findings.length() < dependencies.length() {
    findings.append(
      @network.findings(collect_host("", "a", None).0, check_peer=false),
    )
  }
  Doctor(findings=FixedArray::from_array(findings))
}

///|
/// Probe each CLI without a session, network operation or captured output.
/// Events survive a lost runner, including failure results of earlier steps.
async fn preflight(job : @jobs.Job) -> @core.Answer {
  for name in dependencies {
    job.step(name, () => {
      let ok = if executable(name) is Some(path) {
        @async.with_timeout(3000, () => {
          @process.run(
            path,
            ["--help"],
            stdin=Empty,
            stdout=Discard,
            stderr=Discard,
            inherit_env=false,
            extra_env={ "PATH": @env.get_env_vars().get("PATH").unwrap_or("") },
          ).exit_code ==
          0
        }) catch {
          _ => false
        }
      } else {
        false
      }
      job.emit({ "dependency": Json::string(name), "ok": Json::boolean(ok) })
    })
  }
  let results : Map[String, Bool] = Map([])
  for event in @jobs.events(job.store, job.id, 0L).0 {
    if event is Object(fields) && fields.get("dependency") is Some(String(name)) {
      results[name] = fields.get("ok") is Some(True)
    }
  }
  Doctor(
    findings=FixedArray::from_array(
      dependencies
      .iter()
      .filter_map(name => {
        if results.get(name) == Some(true) {
          None
        } else {
          Some(missing(name))
        }
      })
      .collect(),
    ),
  )
}
