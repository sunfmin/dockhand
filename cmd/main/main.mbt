///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Network
  Changes
  Db
  Request
  Preflight
  Job
  Operator
  Serve
  Help
}

///|
impl @help.Command for Command with fn help(self) {
  match self {
    Doctor =>
      @help.CommandHelp::new(
        "doctor",
        group=by_the_agent,
        text=(
          #|Check dependencies and network health on the local or serving machine without opening a local store. This quick viewer read checks PATH for tailscale, rex and optokens, reads Tailscale and Rex status, inspects UDP sockets and lists UPnP mappings. Allow {const:READ_MS} ms for upnpc and {const:PROBE_MS} ms per other check. Use network diagnose for peer evidence.
          #|
          #|Answers `{"findings": [{"finding": "…", "fix": "…"}]}`, empty when there is nothing to fix.
        ),
      )
    Network =>
      @help.CommandHelp::new(
        "network",
        group=by_the_agent,
        text=(
          #|Diagnose a peer on the local or serving machine, or replay authorized observations offline. Both are quick viewer reads.
          #|
          #|Run dockhand network diagnose desk. For relay counters add --relay-port with the UDP destination port. Local snapshots can show visibility and counters. Use replay with attributed samples to determine the payload path. Use the unique Tailscale hostname, stable ID or address in this observer's view. Run on the other end with --side b and the reverse peer. Neither command contacts the peer. Allow {const:READ_MS} ms for upnpc and {const:PROBE_MS} ms per other check. Rex autostart is disabled. No API token is needed locally.
          #|
          #|Answers {"observations":{"kind":"dockhand.observations","version":1,"start_ms":10,"end_ms":20,"hosts":[],"samples":[]},"directions":[…],"findings":[{"finding":"…","fix":"…"}]}. Exit zero means a report is available. Missing evidence leaves path unknown.
          #|
          #|Run dockhand network diagnose desk | jq '.observations' | dockhand network replay - or pass a file up to {const:MAX_FILE} bytes. Replay waits up to {const:READ_MS} ms for input. For two saved reports use jq -s 'map(.observations) | {kind:.[0].kind,version:.[0].version,start_ms:map(.start_ms)|min,end_ms:map(.end_ms)|max,hosts:map(.hosts) | add,samples:map(.samples) | add}' a.json b.json | dockhand network replay -. Combine only the same pair and time period. See dockhand help observations for the fields. Unsupported kinds, versions and fields are refused.
        ),
        args=[
          @help.Arg::positional("verb", help="Read operation.", values=[
            ("diagnose", "Sample local status."),
            ("replay", "Analyze one observations object."),
          ]),
          @help.Arg::positional(
            "target",
            help="Peer for diagnose, observations file or - for replay. API fields are peer and observations respectively.",
          ),
          @help.Arg::option(
            "side",
            help="Local end a (default) or b for diagnose.",
          ),
          @help.Arg::option(
            "relay-port",
            help="Also inspect Linux conntrack UDP entries for this destination port.",
          ),
        ],
      )
    Changes =>
      @help.CommandHelp::new(
        "changes",
        group=by_the_agent,
        text=(
          #|Read local or served changes after a snapshot. Start from the cursor in db export. Viewers can follow the same store across restarts.
          #|
          #|The answer {"changes":[],"cursor":"0"} gives the next opaque cursor. Rows have cursor, at, kind, id, from and to. A null side means creation or removal. If cursor_expired, export again. With --follow the stream sends one {"event":{…}} per change until disconnected.
        ),
        args=[
          @help.Arg::option(
            "since",
            help="Start after this cursor. Omit to read all retained changes.",
          ),
          @help.Arg::option(
            "kind",
            help="Filter by change kind, e.g. credential. The JSON field is change_kind.",
          ),
          @help.Arg::option(
            "limit",
            help="Maximum changes per page.",
            default=@core.PAGE_SIZE.to_string(),
          ),
          @help.Arg::flag("follow", help="Keep streaming as writes commit."),
        ],
        stream=true,
      )
    Db =>
      @help.CommandHelp::new(
        "db",
        group=by_the_agent,
        text=(
          #|Export the local or serving machine’s SQLite store in one snapshot. Requires admin. Protect the output as it includes personal contacts, hashes and audit history.
          #|
          #|The quick command dockhand db export returns {"version":1,"tables":{…},"cursor":"0"} with schema version, rows by table and a recovery cursor. On store_newer upgrade Dockhand before opening this store.
        ),
        args=[
          @help.Arg::positional("verb", help="Store operation.", values=[
            ("export", "Read a JSON snapshot."),
          ]),
        ],
      )
    Request =>
      @help.CommandHelp::new(
        "request",
        group=by_the_agent,
        text=(
          #|Read one versioned request on the caller and run it locally or through --server. Use - for stdin.
          #|
          #|For example, echo '{"kind":"dockhand.request","version":{const:VERSION},"command":"doctor"}' | dockhand request - answers {"findings":[]} on a ready machine. The command determines writes, streams, roles and output. See dockhand help api. Unknown fields, kinds and versions are refused. Maximum input is {const:MAX_FILE} bytes.
        ),
        args=[
          @help.Arg::positional(
            "file",
            help="A UTF-8 JSON request file or - for stdin.",
          ),
        ],
      )
    Preflight =>
      @help.CommandHelp::new(
        "preflight",
        group=by_the_agent,
        text=(
          #|Queue a job on the local or serving machine to check whether tailscale, rex and optokens answer --help within three seconds each. Requires editor.
          #|
          #|Run dockhand preflight run-1 --wait for doctor findings. Without --wait the answer is {"job":"1","status":"queued","changed":true,"undo":null,"irreversible":"…"}. The checks may run immediately and job history is retained. Retry with the same key to recover {"job":"1","changed":false}. Use a new key for a fresh check.
          #|
          #|Follow progress with job follow. Each event has dependency and ok fields. A timed out wait returns the job state with timed_out set to true and exits {const:TIMEOUT}.
        ),
        args=[
          @help.Arg::positional(
            "key",
            help="A unique nonsecret request key, e.g. run-1.",
          ),
          @help.Arg::flag(
            "dry-run",
            help="Preview without recording or starting a job.",
          ),
          @help.Arg::flag("wait", help="Wait for the final findings."),
          @help.Arg::option(
            "timeout",
            help="Bound --wait in seconds.",
            value_name="SECONDS",
          ),
        ],
      )
    Job =>
      @help.CommandHelp::new(
        "job",
        group=by_the_agent,
        text=(
          #|List or follow jobs on the local or serving machine. Viewers can read jobs. Editors can cancel or resume.
          #|
          #|List returns {"jobs":[{"job":"1","status":"queued","command":{…}}]}. Show returns one state with answer when done or why on failure. Wait returns the answer or lost state. A timeout adds timed_out and exits {const:TIMEOUT}. Follow streams {"event":{…}} before the answer.
          #|
          #|Cancel stops work at a checkpoint. Resume requeues a lost job after its runner lease expires. Both return state and changed, with undo set to null and an irreversible reason on change because work can start or stop immediately. Use --dry-run to preview. Missing IDs give no_job. Run is the internal local runner and prints nothing.
        ),
        args=[
          @help.Arg::positional("verb", help="Job operation.", values=[
            ("list", "List jobs."),
            ("show", "Read state."),
            ("wait", "Wait for the answer."),
            ("follow", "Stream progress."),
            ("cancel", "Stop a job."),
            ("resume", "Recover a lost job."),
            ("run", "Internal local runner."),
          ]),
          @help.Arg::positional(
            "id",
            help="The job ID. Omit for list.",
            required=false,
          ),
          @help.Arg::option(
            "timeout",
            help="Bound wait in seconds.",
            value_name="SECONDS",
          ),
          @help.Arg::flag("dry-run", help="Preview cancel or resume."),
        ],
        stream=true,
      )
    Operator =>
      @help.CommandHelp::new(
        "operator",
        group="Run by the operator",
        text=(
          #|Manage credentials on the local or serving machine. Bootstrap locally with dockhand operator issue --operator ops --role admin. Save the token in the dockhand optokens profile under DOCKHAND_OPERATOR_TOKEN.
          #|
          #|Admin issue returns {"operator":"ops","role":"admin","credential":"…","token":"…","changed":true,"undo":["…"]}. The token appears once and the store keeps its hash. A preview returns null for token. A retry returns changed false without a token or undo. For credential_exists, revoke before changing role or contact.
          #|
          #|List returns {"credentials":[{"credential":"…","operator":"ops","role":"admin","issued":0,"contact":""}]}. Contacts are masked unless an admin requests --reveal. Issued is milliseconds since the epoch.
          #|
          #|Admin revoke returns {"plan":"…","plan_id":"…","plan_expires":0,"confirm":"…","changed":false}. Review before confirming on the same store as the same operator. Expiry is milliseconds since the epoch. A changed, used or expired plan needs a fresh review. Confirmation and --dry-run return changed and credentials ended. On change undo is null with an irreversible reason because a revoked token cannot be restored.
        ),
        args=[
          @help.Arg::positional("verb", help="Credential operation.", values=[
            ("issue", "Issue one credential."),
            ("revoke", "End access."),
            ("list", "Read live credentials."),
          ]),
          @help.Arg::option("operator", help="Name for issue or revoke."),
          @help.Arg::option(
            "role",
            help="Role for issue.",
            values=@core.Role::all().map(role => {
              (@help.Table::code(role), @help.Table::help(role))
            }),
          ),
          @help.Arg::option("contact", help="Optional contact for issue."),
          @help.Arg::option(
            "credential",
            help="Limit revoke to one credential ID.",
          ),
          @help.Arg::option(
            "confirm",
            help="Run the reviewed revoke plan by ID.",
          ),
          @help.Arg::flag("reveal", help="List full contacts as admin."),
          @help.Arg::flag(
            "dry-run",
            help="Preview issue or revoke without saving a plan.",
          ),
        ],
      )
    Serve =>
      @help.CommandHelp::new(
        "serve",
        group="Run by the operator",
        text=(
          #|Start a loopback HTTP service on this machine and recover lost jobs. Each command requires a bearer credential even on loopback.
          #|
          #|Read {"serving":"http://127.0.0.1:7878"} from stdout and use the returned URL with --server. External binds give not_loopback. For listen_failed try 127.0.0.1:0. Request summaries go to stderr. SIGTERM drains active requests. See dockhand help api.
        ),
        args=[
          @help.Arg::option(
            "listen",
            help="Loopback address and port. Use port 0 for a free port.",
            default="127.0.0.1:7878",
          ),
        ],
      )
    Help =>
      @help.CommandHelp::new(
        "help",
        group=by_the_agent,
        text="Read the local manual. Use help api for HTTP or help all for every command.",
        args=[
          @help.Arg::positional("topic", help="Topic or all.", required=false),
        ],
      )
  }
}

///|
/// The parser and HTTP routes use the same command descriptions.
fn manual() -> @help.Help[Command] {
  let manual = @help.Help::new(
    @core.binary,
    text=(
      #|Dockhand checks a Mac development host or Linux relay for network diagnostics. Run dockhand doctor first and dockhand <command> --help before using a command. Use dockhand help all for the manual.
      #|
      #|Each machine owns its SQLite store under $XDG_DATA_HOME/dockhand/dockhand.db (default ~/.local/share/dockhand/dockhand.db). Opening it migrates it. A write uses a transaction. A dry run rolls back. Follow a db export cursor with changes --since.
      #|
      #|Local commands have admin access. For loopback HTTP, issue an operator credential locally, save it in the dockhand optokens profile as DOCKHAND_OPERATOR_TOKEN and start dockhand serve. Pass its printed URL with --server. The client reads the field from the injected environment or optokens get. External addresses are refused pending host authorization. Roles are cumulative.
      #|
      #|{table:role}
      #|
      #|Writes and contact reveals are audited, including refusals. Previews leave no audit row. Revocation needs a confirmed plan.
      #|
      #|Commands print one JSON object. Help and --version print text. Streams emit JSON events first. Serve prints its URL when ready. The internal job runner writes its result to SQLite. A refusal has error and faults, each with code, message and fix. The first code determines the nonzero exit.
      #|
      #|{table:refusal}
    ),
    args=[
      @help.Arg::option(
        "db",
        help="The SQLite store; made, with its directory, when first opened. `$XDG_DATA_HOME/dockhand/dockhand.db` when not given. With `--server`, the server's.",
        value_name="PATH",
        env="DOCKHAND_DB",
      ),
      @help.Arg::option(
        "server",
        help="A `dockhand serve` to send each command to, in place of running it here.",
        value_name="URL",
        env="DOCKHAND_SERVER",
      ),
    ],
    commands=[
      // in the order `help` lists them
      Doctor,
      Network,
      Changes,
      Db,
      Request,
      Preflight,
      Job,
      Operator,
      Serve,
      Help,
    ],
  )
  manual
  .table("refusal", @core.Refusal::all())
  .table("role", @core.Role::all())
  .constant("READ_MS", @service.READ_MS)
  .constant("PROBE_MS", @service.PROBE_MS)
  .constant("MAX_FILE", @core.MAX_FILE)
  .constant("VERSION", @core.VERSION)
  .constant("TIMEOUT", @core.Answer::TimedOut(state="").exit_code().get())
  .topic(
    @help.Topic::new(
      "observations",
      (
        #|Replay sanitized network measurements from authorized observers.
        #|
        #|A dockhand.observations object covers one pair of machines a and b, one VPN and one UDP relay. Assign these aliases yourself and keep the same node and socket identities throughout each bundle. Use integer Unix start_ms and end_ms. The analysis uses complete intervals in this window. Align clocks before joining views. Inspect the window before acting on historical data.
        #|
        #|hosts holds local snapshots by side and time. A missing field means unknown. tailscale and rex give system and embedded status. peer, active, endpoint (current UDP port), tx_bytes and rx_bytes come from the selected system peer. advertised holds Self.Addrs ports, system_udp and rex_udp the observed lsof bindings. mappings lists external and internal UDP ports for this LAN client. forwarding is Linux IPv4 forwarding. With relay_port, connections, original_bytes and reply_bytes are totals over matching UDP conntrack tuples. translated_ports lists the reply source ports where destination translation is visible. A socket, a mapping and cumulative counters cannot establish a payload path.
        #|
        #|samples takes independent attributed observations, for example {"source":"relay","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":1,"start_ms":10,"end_ms":20,"measure":"payload","path":"udp","value":100}. Use source a, b or relay, node system or rex and side of origin a or b. Match the positive attempt id, ports and interval across sources. Keep unrelated attempts separate. Omit all names, addresses and content.
        #|
        #|For payload (attributed byte delta), candidate (zero) and probe (RTT ms or -1 for loss), use path direct, udp or derp. With path unknown use request (ms or -1 for failure), transfer (delivered bytes), denied (zero), or physical byte deltas to_vpn, from_vpn and bypass for the specified direction. A confirmed detour needs both VPN legs. Review suggested DIRECT rules manually. Dockhand never edits the proxy.
        #|
        #|directions gives node, from, to, a_port, b_port, observed path or varying, events with id, interval, sources, path and vpn, and outside (excluded samples). Null ports mean no attributed samples. In that case snapshots lists source, start_ms, end_ms and the directional counter_bytes at each host, null when unavailable. Check each event for unknown paths. probes_lost uses probes_sent as denominator. failed_requests is separate. probe_ms, request_ms and bytes_per_second each give count, median and p95.
      ),
    ),
  )
  .topic(
    @help.Topic::new(
      "api",
      @serve.api(
        @core.binary,
        paths(manual).map(path => (path.1, path.2)),
        streams=streams(manual),
      ) +
      (
        $|
        $|
        $|Send Authorization with Bearer and the operator token on each POST. Include "kind":"dockhand.request","version":\{@core.VERSION} beside command. The verb, positional fields and named options use the names from command help with underscores replacing hyphens. Use JSON booleans for flags and integers for timeouts. Omit global transport options, wait and the preflight timeout.
        $|
        $|For example, POST /preflight with {"kind":"dockhand.request","version":\{@core.VERSION},"command":"preflight","key":"run-1","dry_run":true}.
      ),
    ),
  )
}

///|
/// The commands `serve` answers, each by its path: every command of the
/// manual except local transport, runner and help commands.
fn paths(manual : @help.Help[Command]) -> Array[(Command, String, String)] {
  // `job run` is the binary's own, never sent to a server.
  manual
  .paths(served=command => !(command is (Serve | Help | Request)))
  .filter(path => path.1 != "/job/run")
}

///|
/// The paths of the commands whose help declares them streams.
fn streams(manual : @help.Help[Command]) -> Array[String] {
  paths(manual)
  .filter(path => @help.Command::help(path.0).stream())
  .map(path => path.1)
}

///|
/// Prints `answer` and exits with its code.
fn finish(answer : @core.Answer) -> Unit {
  @output.answer(ToJson::to_json(answer))
  exit(answer)
}

///|
/// Exits with `answer`'s code, once it is printed.
fn exit(answer : @core.Answer) -> Unit {
  let code = answer.exit_code().get()
  if code != 0 {
    @env.exit(code)
  }
}

///|
/// Answers `help`: the index with no topic, else the topic, `all` the whole
/// manual.
fn help(manual : @help.Help[Command], args : @argparse.Matches) -> Unit {
  let topic = value(args, "topic")
  let answer = try {
    if topic == "" {
      manual.index()
    } else {
      manual.topic_help(topic)
    }
  } catch {
    Faults(faults) => return finish(@core.Answer::usage(faults.join("; ")))
  }
  @output.markdown(answer)
}

///|
/// Entry point: parse argv into a `Request`, carry it to `handle`, print its
/// `Answer` with the exit code it derives.
async fn main {
  let argv = @env.args()[1:].to_owned()
  if argv == ["--version"] {
    @output.markdown("\{@core.binary} \{version}")
    return
  }
  let manual = manual()
  match manual.parse(argv, env=@env.get_env_vars()) {
    Answer(text) => @output.markdown(text)
    Refused(why) => finish(@core.Answer::usage(why))
    Run(Doctor, args) => finish(carry(Doctor, args))
    Run(Network, args) => {
      let target = value(args, "target")
      if value(args, "verb") == "replay" {
        if given(args, "side") is Some(_) ||
          given(args, "relay-port") is Some(_) {
          return finish(
            @core.Answer::usage(
              "Use --side and --relay-port only with diagnose.",
            ),
          )
        }
        match @service.read_request(target, replay=true) {
          Err(answer) => finish(answer)
          Ok(request) => finish(carry(request, args))
        }
      } else {
        let relay_port = match given(args, "relay-port") {
          None => None
          Some(raw) =>
            match whole(raw) {
              Some(port) => Some(port)
              None =>
                return finish(
                  @core.Answer::usage(
                    "Supply a UDP --relay-port from 1 to 65535.",
                  ),
                )
            }
        }
        finish(
          carry(
            Diagnose(
              peer=target,
              side=given(args, "side").unwrap_or("a"),
              relay_port~,
            ),
            args,
          ),
        )
      }
    }
    Run(Changes, args) => {
      let since = given(args, "since")
      let follow = flag(args, "follow")
      let change_kind = given(args, "kind")
      guard whole(value(args, "limit")) is Some(limit) else {
        return finish(@core.Answer::usage("Use a positive --limit."))
      }
      stream(Changes(since~, follow~, change_kind~, limit~), args)
    }
    Run(Db, args) => finish(carry(Db(Export), args))
    Run(Request, args) =>
      match @service.read_request(value(args, "file")) {
        Err(answer) => finish(answer)
        Ok(request) =>
          match request {
            Job(_) | Changes(..) => stream(request, args)
            _ => finish(carry(request, args))
          }
      }
    Run(Preflight, args) => preflight(args)
    Run(Job, args) => job(args)
    Run(Operator, args) => operator(args)
    Run(Serve, args) => serve(manual, args)
    Run(Help, args) => help(manual, args)
  }
}

///|
/// The one value an argument was given; empty when it was given none.
fn value(args : @argparse.Matches, name : String) -> String {
  match args.values.get(name) {
    Some([value, ..]) => value
    _ => ""
  }
}

///|
/// Optional CLI text follows the same convention across commands.
fn given(args : @argparse.Matches, name : String) -> String? {
  match value(args, name) {
    "" => None
    text => Some(text)
  }
}

///|
fn flag(args : @argparse.Matches, name : String) -> Bool {
  args.flags.get(name) is Some(true)
}

///|
/// The store's path: `--db` or `DOCKHAND_DB`, else in the XDG data directory.
fn store(args : @argparse.Matches) -> String {
  @db.path(value(args, "db"), name=@core.binary, env=@env.get_env_vars())
}

///|
/// Carries `request` to `handle`: to the server `--server` names when it
/// names one, otherwise this process acts as the local administrator.
async fn carry(
  request : @core.Request,
  args : @argparse.Matches,
) -> @core.Answer {
  match value(args, "server") {
    "" => @service.handle(request, caller=@core.here, db=store(args))
    server => @service.call(server, request)
  }
}

///|
/// Answers `serve`: serves every command until sent SIGTERM or SIGINT, and
/// prints a refusal only when it cannot serve; once it listens it has
/// printed its first line itself.
async fn serve(manual : @help.Help[Command], args : @argparse.Matches) -> Unit {
  @signal.set_global_cancellation_signals([SIGTERM, SIGINT])
  let refused = @service.serve(
    value(args, "listen"),
    paths=paths(manual).map(path => path.1),
    streams=streams(manual),
    db=store(args),
  )
  if refused is Some(answer) {
    finish(answer)
  }
}

///|
/// Runs the stream command `request`: in this process, on stdin and stdout,
/// or on the server `--server` names, stdin sent as it is read,
/// each event printed as it happens, then its answer; exits with the
/// answer's code.
async fn stream(request : @core.Request, args : @argparse.Matches) -> Unit {
  let answer = match value(args, "server") {
    "" =>
      @stream.here((_, events) => {
        @service.handle(request, caller=@core.here, db=store(args), events~)
      })
    server => @service.call_stream(server, request)
  }
  exit(answer)
}

///|
/// Wait only after a real submission. A preview has no runner.
async fn preflight(args : @argparse.Matches) -> Unit {
  let dry_run = flag(args, "dry-run")
  let wait = flag(args, "wait")
  if (dry_run && wait) || (!wait && value(args, "timeout") != "") {
    return finish(
      @core.Answer::usage(
        "Use --timeout with --wait and omit --wait for a preview.",
      ),
    )
  }
  guard seconds(args) is Ok(timeout) else {
    return finish(
      @core.Answer::usage("`--timeout` is a whole number of seconds"),
    )
  }
  match carry(Preflight(key=value(args, "key"), dry_run~), args) {
    Queued(job~, ..) if wait => stream(Job(Wait(id=job, timeout~)), args)
    answer => finish(answer)
  }
}

///|
/// `job <verb> [<id>]`: `run` here, the runner; every other verb as a stream,
/// here or on the server `--server` names.
async fn job(args : @argparse.Matches) -> Unit {
  let dry_run = flag(args, "dry-run")
  let id = value(args, "id")
  let verb = value(args, "verb")
  if (dry_run && !(verb is ("cancel" | "resume"))) ||
    (verb != "wait" && value(args, "timeout") != "") ||
    (verb == "list" && id != "") ||
    (verb == "run" && value(args, "server") != "") {
    return finish(
      @core.Answer::usage(
        "Check dockhand job --help for the arguments of this verb.",
      ),
    )
  }
  if verb == "run" {
    let refused = @service.run(given(args, "id"), db=store(args))
    if refused is Some(answer) {
      finish(answer)
    }
    return
  }
  if verb != "list" && id == "" {
    return finish(@core.Answer::usage("`job \{verb}` takes a job's id"))
  }
  guard seconds(args) is Ok(timeout) else {
    return finish(
      @core.Answer::usage("`--timeout` is a whole number of seconds"),
    )
  }
  let verb : @core.JobVerb = match verb {
    "list" => List
    "show" => Show(id~)
    "wait" => Wait(id~, timeout~)
    "follow" => Follow(id~)
    "cancel" => Cancel(id~, dry_run~)
    _ => Resume(id~, dry_run~)
  }
  stream(Job(verb), args)
}

///|
/// `--timeout`: none when not given, or why not.
fn seconds(args : @argparse.Matches) -> Result[Int32?, Unit] {
  match value(args, "timeout") {
    "" => Ok(None)
    text =>
      match whole(text) {
        Some(n) if n >= 0 && n <= 2147483 => Ok(Some(n))
        _ => Err(())
      }
  }
}

///|
/// `text` read as a whole number, if it is one.
fn whole(text : String) -> Int32? {
  Some(@string.parse_int(text)) catch {
    _ => None
  }
}

///|
/// `operator <verb>`: `issue` takes `--operator` and `--role`, `revoke`
/// `--operator`; here or on the server `--server` names.
async fn operator(args : @argparse.Matches) -> Unit {
  let operator = value(args, "operator")
  let action = value(args, "verb")
  if (
      action != "issue" &&
      (given(args, "role") != None || given(args, "contact") != None)
    ) ||
    (
      action != "revoke" &&
      (given(args, "credential") != None || given(args, "confirm") != None)
    ) ||
    (action != "list" && flag(args, "reveal")) ||
    (action == "list" && (operator != "" || flag(args, "dry-run"))) {
    return finish(
      @core.Answer::usage(
        "Check dockhand operator --help for the arguments of this verb.",
      ),
    )
  }
  let verb : @core.OperatorVerb = match (action, operator) {
    ("list", _) => List(reveal=flag(args, "reveal"))
    (verb, "") =>
      return finish(
        @core.Answer::usage("`operator \{verb}` takes `--operator <name>`"),
      )
    ("issue", _) => {
      guard @core.Role::parse(value(args, "role")) is Some(role) else {
        return finish(
          @core.Answer::usage(
            "`operator issue` takes `--role`, one of the roles",
          ),
        )
      }
      Issue(
        operator~,
        role~,
        contact=value(args, "contact"),
        dry_run=flag(args, "dry-run"),
      )
    }
    _ =>
      Revoke(
        operator~,
        credential=given(args, "credential"),
        confirm=given(args, "confirm"),
        dry_run=flag(args, "dry-run"),
      )
  }
  finish(carry(Operator(verb), args))
}
