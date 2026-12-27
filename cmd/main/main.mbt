///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Legacy
  Report
  Ls
  Inspect
  Enroll
  Unenroll
  Environment
  Mac
  Network
  Mapping
  Migrate
  User
  Dev
  Here
  Tools
  Back
  Proxy
  Rex
  Service
  RelayHost
  Relay
  Incidents
  Changes
  Db
  Backup
  Verify
  Restore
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
    Legacy =>
      @help.CommandHelp::new(
        "legacy",
        group="Run by the operator",
        text=(
          #|Run dockhand legacy as owner on the local or authenticated serving machine. This synchronous precheck reads known managers, versions and current SQLite intent without initializing a store. It contacts no gateway. Run once per account and separately on the relay.
          #|
          #|Example fields include {"retire":false,"versions":{"dockhand":"…","os":"…","rex":"…","tailscale":"…"},"renewers":{"rex":true,"tailscale":null},"relay_units":null,"intent":{"cursor":"1","scheduler_build":"…","rex":{"imported":null,"port":-1,"revision":"0"}},"legacy":[{"source":"…","duty":"…","command":"mapping import","requires":"…","verify":"…","gap":"…","rollback":"…","dockhand":"…","legacy_version":null,"acceptance":"pending","retire":false}]}.
          #|
          #|True means a known job or file exists. False covers just the checked names. Null means unavailable or inapplicable. Inspect other accounts, timers, boot loaders and custom jobs independently. For missing observations check Python 3.9+, manager access, platform and store version. Compare relay_units with relay ls. A scheduler build is stored intent. Check service status and the installed executable separately.
          #|
          #|## Retirement checklist
          #|
          #|Use Dockhand independently first. For rebuild follow dockhand help onboard. For takeover run doctor, ls, report and inspect before reviewing enroll for the complete local duties. Back up existing enrollment and verify it before changes. For UDP takeover follow dockhand mapping --help. As the personal proxy holder run dockhand proxy legacy and follow dockhand proxy --help. Use the enrollment revision-checked undo or review restore. Recreate relay entries on separate ports, verify both directions before publishing and keep the previous route. Follow dockhand help operations for relay rollback and employee moves.
          #|
          #|Keep the legacy rows as evidence for the separate owners of mac-studio-setup and mac-host. Prefix command with dockhand and consult its command help for arguments. Record each deployed script revision or digest, observed binary versions, acceptance time, redacted result and recovery evidence privately per duty and machine. Null legacy_version requires independent verification. Empty commands are excluded. Orca Server stays excluded. Leave existing services, keys and unrelated jobs alone. For each Mac holder start with dockhand here status, tools path and proxy legacy. On the personal Mac check dockhand back status and preview dockhand back setup PEER --dry-run. Verify each duty independently.
          #|
          #|Rehearse switches in isolation. Preserve each original job and configuration. Stop on any gap. Defer migration acceptance until coverage is complete. Require successful real-machine verification and rollback evidence for each affected item before separate retirement review. Exit zero supplies a checklist. No result authorizes retirement.
        ),
      )
    Report =>
      @help.CommandHelp::new(
        "report",
        group=by_the_agent,
        text=(
          #|Read a one-shot health and network snapshot (CPU, memory, disk, pressure, users, agents, Rex, network, history, relay, permissions, versions, incidents and recovery) of this machine or the authenticated --server machine. Run dockhand report or POST /report. This viewer read runs inline. It starts no job or stream. Allow several seconds for local probes.
          #|
          #|Answers {"kind":"dockhand.report","version":1,"start_ms":…,"end_ms":…,"scope":"owner","cpu":{…},"memory":{…},"disk":{…},"pressure":{…},"users":[…],"agents":{…},"accounts":[…],"rex":{…},"network":{…},"history":{…},"relay":{…},"permissions":{…},"versions":{…},"incidents":[…],"recovery":{…}}. Times are Unix milliseconds. Exit zero includes partial results. A missing measurement gives reason, at_ms and fix. Check collector access on the executing machine before retrying.
          #|
          #|On macOS hostvitals now samples one second. Fallback and Linux use ps CPU percentages and RSS, df for /, sysctl on Mac and procfs on Linux. CPU load is the one-minute average. Linux busy_percent uses two CPU readings 250 ms apart. Linux pressure is memory PSI some avg10 in percent. versions.os is the kernel release on Linux and product version on Mac. Process CPU uses one core as 100%. RSS sums may count shared memory twice. unmeasured_cpu counts processes excluded from CPU sums for lack of a baseline. Agents count visible codex, claude, gemini and aider processes by executable name. Wrappers can hide them. Counts indicate presence. Check Rex separately for work.
          #|
          #|Local and owner calls include UID totals, per-UID agent counts, managed account state and last recorded tool versions and steps. Viewer and editor see aggregate counts. Rex covers the executing account's default server. See dockhand rex inspect for ownership. Network includes local socket and mapping findings. History summarizes the last 30 minutes of stored samples and path events. Relay checks local intent and observed listeners. Recovery shows the executing account’s scheduler state, scheduled retries, pauses and mapping renewal results. permissions reports root status and on Mac the Screen Sharing grants and daemon Full Disk Access check. Use dockhand incidents and dockhand service status for follow-up.
          #|
          #|A missing or outdated store is left untouched. Use dockhand db export separately to initialize or migrate it after review. Keep the caller's host label alongside each answer when combining machines externally.
        ),
      )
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
    Ls | Inspect => {
      let single = self is Inspect
      @help.CommandHelp::new(
        if single {
          "inspect"
        } else {
          "ls"
        },
        group=by_the_agent,
        text=(
          #|Read the local or serving machine's Tailscale view and local management intent. Viewers can run both quick reads. Admins can inspect their granted host. Try dockhand ls then dockhand inspect net-a/self using a host from nodes. A missing host gives usage. Use inspect --incident ID for the single-row incidents response and cursor even when offline.
          #|
          #|Returns {"scope":"visible","nodes":[{"host":"net-a/self","self":true,"presence":"online","managed":false,"duties":"","revision":0,…}],"cursor":"0"}. A peer's management is unknown here. Names and candidate addresses confer no access. If scope is logged_out, denied, invalid or unavailable, check tailscale status --json on that machine. Retained intent without a sighting has unknown presence.
        ),
        args=if single {
          [
            @help.Arg::positional(
              "host",
              help="Stable tailnet/node ID from ls. Omit with --incident.",
              required=false,
            ),
            @help.Arg::option(
              "incident",
              help="Read one local or served incident by ID from incidents, including resolved evidence.",
            ),
          ]
        } else {
          []
        },
      )
    }
    Environment =>
      @help.CommandHelp::new(
        "environment",
        group=by_the_agent,
        text=(
          #|Read one user's effective environment access on the local or serving machine. A user can request their own operator name. Owners may check any user.
          #|
          #|Run dockhand environment ana for {"environment":"ana","dev":true,"rex":false}. Access requires a live user grant and matching local enrollment.
        ),
        args=[@help.Arg::positional("user", help="User operator name.")],
      )
    Enroll | Unenroll => {
      let add = self is Enroll
      let args = [
        @help.Arg::positional(
          "host",
          help="Stable tailnet/node of self from ls.",
        ),
      ]
      if add {
        args.push(duties())
      }
      @help.CommandHelp::new(
        if add {
          "enroll"
        } else {
          "unenroll"
        },
        group="Run by the operator",
        text=(
          #|Replace or clear the local or serving machine's managed duties. An owner or an admin covering the host and the complete old and new duty sets can authorize this. Only local SQLite intent changes. There is no restart or shell command.
          #|
          #|Try dockhand enroll net-a/self --duties dev,rex --reason setup --dry-run or dockhand unenroll net-a/self --reason retire --dry-run. Remove --dry-run to get plan, plan_id, plan_expires (Unix ms) and confirm. Run the returned confirm line on the same store with the same credential within ten minutes. On plan_changed inspect again.
          #|
          #|A preview or result gives {"management":"net-a/self","before":{…},"after":{…},"changed":true,"undo":["…"]}. Undo checks the resulting revision before restoring previous duties. Repeat without --confirm for changed false. A confirmed plan is single-use. Keep the same --db or --server on returned lines.
        ),
        args=[
          ..args,
          @help.Arg::option(
            "reason",
            help="Required category. Use setup, maintenance, retire or rollback.",
          ),
          @help.Arg::option("confirm", help="Apply the reviewed plan ID."),
          @help.Arg::option(
            "if-revision",
            help="Apply directly against this inspected revision (a decimal string).",
          ),
          @help.Arg::flag("dry-run", help="Preview without saving a plan."),
        ],
      )
    }
    Network =>
      @help.CommandHelp::new(
        "network",
        group=by_the_agent,
        text=(
          #|Diagnose a peer on the local or serving machine, or replay authorized observations offline. These and history are quick viewer reads.
          #|
          #|Run dockhand network plan - with a dockhand.paths object on stdin, or give a file as for replay. This quick viewer read ranks incoming relays, compares actual traffic in both directions and returns one next action. The caller supplies all evidence and runs approved steps on each machine. See dockhand help paths for input, output and recovery.
          #|
          #|Owners can run a quick active upload from this machine to an authorized online peer already running iperf3 on its default port. Run dockhand network throughput net-a/peer --key trial --dry-run. Omit --dry-run to review the plan and run its confirm line. Only this command runs iperf3. The store reserves one attempt per hour, including failures, with {const:TRANSFER_BYTES} payload bytes and {const:READ_MS} ms for iperf3. Check ls and iperf3 on both machines if no measurement returns.
          #|
          #|A new reservation returns changed true, node, key, max_bytes, undo null and irreversible because sent traffic cannot be recalled. A confirmed result adds state and bytes_per_second (null on failure). Retry with the same key without confirmation for changed false and state. Reserved means running or interrupted. Use a new key after the cooldown to retry a failed attempt.
          #|
          #|Run dockhand network history all --from-ms 0 --to-ms 3600000 --view hourly to read the same machine's SQLite history offline. Use local for machine health or a full tailnet/node host ID from ls. History reads samples recorded by the local scheduler (check dockhand service status; empty rows when stopped) and never updates discovery. Time bounds are Unix milliseconds [from,to), decimal strings in requests. Hourly windows require UTC hour boundaries. Use --compare-ms for an equal window starting there.
          #|
          #|The installed scheduler checks presence, Rex, Tailscale, UPnP mapping and IPv4 forwarding each minute. It rotates through online peers, up to four single Tailscale pings per five minutes. Recovery also triggers a fresh patrol and probes. Missing intervals stay empty. Patrols send no throughput traffic.
          #|
          #|Answers rows (newest 500, truncated if more), summary over the whole window, optional comparison and a changes cursor. Loss is lost/sent, mean_ms uses replies and bytes_per_second uses transfer time. Missing denominators give null. Raw rows expire after 30 days. Hourly rows total samples, sent, lost, rtt_ms, bytes, seconds and events per node, metric, path and state. Events retain the first observation and changes in state or path. A path is the probe route alone. A missing reply has unknown path. Tool errors and unparseable output do not count as sent. Other measurements use none.
          #|
          #|Run dockhand network diagnose desk. For relay counters add --relay-port with the UDP destination port. Local snapshots can show visibility and counters. Use replay with attributed samples to determine the payload path. Use the unique Tailscale hostname, stable ID or address in this observer's view. Run on the other end with --side b and the reverse peer. Neither command contacts the peer. Allow {const:READ_MS} ms for upnpc and {const:PROBE_MS} ms per other check. Rex autostart is disabled. No API token is needed locally.
          #|
          #|Answers {"observations":{"kind":"dockhand.observations","version":1,"start_ms":10,"end_ms":20,"hosts":[],"samples":[]},"directions":[…],"findings":[{"finding":"…","fix":"…"}]}. Exit zero means a report is available. Missing evidence leaves path unknown.
          #|
          #|Run dockhand network diagnose desk | jq '.observations' | dockhand network replay - or pass a file up to {const:MAX_FILE} bytes. Replay waits up to {const:READ_MS} ms for input. For two saved reports use jq -s 'map(.observations) | {kind:.[0].kind,version:.[0].version,start_ms:map(.start_ms)|min,end_ms:map(.end_ms)|max,hosts:map(.hosts) | add,samples:map(.samples) | add}' a.json b.json | dockhand network replay -. Combine only the same pair and time period. See dockhand help observations for the fields. Unsupported kinds, versions and fields are refused.
        ),
        args=[
          @help.Arg::positional("verb", help="Network operation.", values=[
            ("throughput", "Upload a bounded test payload after review."),
            ("history", "Read retained samples, hourly totals or events."),
            ("diagnose", "Sample local status."),
            (
              "plan", "Rank relay entries and plan the next safe step. See dockhand help paths.",
            ),
            ("replay", "Analyze one observations object."),
          ]),
          @help.Arg::positional(
            "target",
            help="Full tailnet/node host ID from ls for throughput; full tailnet/node, local or all for history; unique peer hostname, node ID alone or address for diagnose; observations file or - for replay; paths file or - for plan (API field paths). API fields are node for throughput and history, peer for diagnose and observations for replay.",
          ),
          @help.Arg::option("key", help="Unique throughput attempt ID."),
          @help.Arg::option("confirm", help="Reviewed throughput plan ID."),
          @help.Arg::flag(
            "dry-run",
            help="Preview the throughput reservation offline.",
          ),
          @help.Arg::option("from-ms", help="Start of history, included."),
          @help.Arg::option("to-ms", help="End of history, excluded."),
          @help.Arg::option("compare-ms", help="Start of comparison window."),
          @help.Arg::option(
            "view",
            help="History as raw (default), hourly or events.",
          ),
          @help.Arg::option(
            "path",
            help="Filter history by direct, derp, relay, unknown, none or all (default).",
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
    Incidents =>
      @help.CommandHelp::new(
        "incidents",
        group=by_the_agent,
        text=(
          #|Read local or served incident history as a viewer. Run dockhand inspect --incident 1 for one row. An unknown ID gives usage.
          #|
          #|Answers {"incidents":[{"id":"1","object":"rex","action":"status","opened":100,"resolved":null,"job":"3","reason":"timeout"}],"cursor":"4"}. Times are Unix ms. A null resolution means paused. Follow with changes --kind incident --since 4 --follow. After cursor_expired read incidents again.
        ),
      )
    RelayHost => host_help()
    Relay => relay_help()
    Mac => mac_help()
    Mapping => mapping_help()
    Migrate => migrate_help()
    User => user_help()
    Dev => dev_help()
    Here => here_help()
    Tools => tools_help()
    Back => back_help()
    Proxy => proxy_help()
    Rex => rex_help()
    Service => service_help()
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
          #|Export the local or serving machine’s SQLite store in one snapshot. Requires owner. Protect the output as it includes personal contacts, hashes and audit history.
          #|
          #|The quick command dockhand db export returns {"version":{const:SCHEMA},"tables":{…},"cursor":"0"} with schema version, rows by table and a recovery cursor. On store_newer upgrade Dockhand before opening this store.
        ),
        args=[
          @help.Arg::positional("verb", help="Store operation.", values=[
            ("export", "Read a JSON snapshot."),
          ]),
        ],
      )
    Backup =>
      @help.CommandHelp::new(
        "backup",
        group="Run by the operator",
        text=(
          #|Read one enrollment on the local or serving machine as an encrypted backup. Requires owner and the dockhand optokens field DOCKHAND_BACKUP_KEY there, a dedicated Fernet key (32 random bytes in padded URL-safe base64). Keep the same field available to verify and restore.
          #|
          #|Run `dockhand backup > new.json && dockhand verify new.json` before replacing an earlier copy. This quick read returns {"kind":"dockhand.backup","version":{const:BACKUP_VERSION},"sealed":"…"}. Each encryption uses fresh randomness. The caller handles scheduling and off-site storage.
          #|
          #|The snapshot contains duties, revision, change cursor and schema metadata. Identity, grants, credentials, jobs and history stay local. With multiple retained enrollments run once per --host from dockhand ls. Empty duties restore as unenrolled. To export the previous duties after a restore run dockhand backup --rollback ID. For missing keys check optokens on the machine executing the command.
        ),
        args=[
          @help.Arg::option(
            "host",
            help="Select a retained tailnet/node enrollment.",
          ),
          @help.Arg::option(
            "rollback",
            help="Return the sealed copy for a restore plan ID.",
          ),
        ],
      )
    Verify | Restore => {
      let args = [
        @help.Arg::positional(
          "file",
          help="Backup JSON on the caller or - for stdin. The API field archive holds the object.",
        ),
      ]
      if self is Restore {
        args.push(
          @help.Arg::option(
            "host",
            help="Required destination. Confirm the current self ID from dockhand ls.",
          ),
        )
        args.push(
          @help.Arg::flag(
            "dry-run",
            help="Preview without saving a plan or rollback copy.",
          ),
        )
        args.push(
          @help.Arg::option("confirm", help="Apply this reviewed plan once."),
        )
      }
      @help.CommandHelp::new(
        if self is Verify {
          "verify"
        } else {
          "restore"
        },
        group="Run by the operator",
        text=if self is Verify {
          (
            #|Authenticate and migrate a backup in temporary SQLite on the local or serving machine. This quick owner read needs the original DOCKHAND_BACKUP_KEY in dockhand optokens. It leaves the live store alone.
            #|
            #|Try `dockhand backup | dockhand verify -` for {"verified":true,"schema":{const:SCHEMA},"duties":"dev,rex","revision":"1","cursor":"1"}. Revision and cursor refer to the source. Use an intact backup of up to {const:MAX_FILE} bytes. For unknown_version upgrade Dockhand.
          )
        } else {
          (
            #|Restore one backup to the verified local or serving node as owner. This quick write needs dockhand optokens field DOCKHAND_BACKUP_KEY and the current Tailscale self identity even on the original machine. Existing grants on the destination can become effective again.
            #|
            #|Run dockhand restore new.json --host net-a/self --dry-run after checking dockhand ls. Remove --dry-run for {"plan":"…","plan_id":"…","plan_expires":0,"confirm":"…","changed":false}. Review the before and after duties. Repeat with the same backup and credential and --confirm ID within ten minutes. Feed the original JSON on stdin for the returned confirm line. On plan_changed inspect and review again.
            #|
            #|A preview or application gives {"management":"net-a/self","before":{…},"after":{…},"changed":true,"undo":["…"]}. Application also returns rollback, the ID for backup --rollback. Undo checks the local revision. Keep the same --db or --server. Repeating without --confirm when duties match returns changed false. A damaged, oversized (over {const:MAX_FILE} bytes) or incompatible backup needs a verified copy.
          )
        },
        args~,
      )
    }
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
          #|Run dockhand preflight run-1 to review its plan. Run the returned confirm line with --wait for doctor findings. Without --wait the answer is {"job":"1","status":"queued","changed":true,"undo":null,"irreversible":"…"}. The checks may run immediately and job history is retained. Retry with the same key to recover {"job":"1","changed":false}. Use a new key for a fresh check.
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
          @help.Arg::option("confirm", help="Reviewed preflight plan ID."),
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
          #|Cancel stops work at a checkpoint. Resume requeues a lost job after its runner lease expires. Both return state and changed, with undo set to null and an irreversible reason on change because work can start or stop immediately. Run the returned confirm line to authorize a change. Use --dry-run to preview. Missing IDs give no_job. Run is the internal local runner and prints nothing.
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
          @help.Arg::option(
            "confirm",
            help="Reviewed cancel or resume plan ID.",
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
          #|Manage credentials on the local or serving machine. Bootstrap locally with dockhand operator issue --operator ops --role owner. Admin grants require --host and --duties. User grants require --host and dev, rex or both in --duties. Revoke and reissue older unscoped admin grants locally. Save the token in the dockhand optokens profile under DOCKHAND_OPERATOR_TOKEN.
          #|
          #|Owner issue returns {"operator":"ops","role":"owner","credential":"…","token":"…","changed":true,"undo":["…"]}. The token appears once and the store keeps its hash. A preview returns null for token. A retry returns changed false without a token or undo. For credential_exists, revoke before changing role or contact.
          #|
          #|List returns {"credentials":[{"credential":"…","operator":"ops","role":"owner","issued":0,"contact":""}]}. Contacts are masked unless an owner requests --reveal. Issued is milliseconds since the epoch.
          #|
          #|Owner revoke returns {"plan":"…","plan_id":"…","plan_expires":0,"confirm":"…","changed":false}. Review before confirming on the same store as the same operator. Expiry is milliseconds since the epoch. A changed, used or expired plan needs a fresh review. Confirmation and --dry-run return changed and credentials ended. On change undo is null with an irreversible reason because a revoked token cannot be restored.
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
          @help.Arg::option(
            "host",
            help="Required tailnet/node for admin and user grants.",
          ),
          duties(),
          @help.Arg::option(
            "peer",
            help="Bind to this Tailscale caller tailnet/node instead of loopback.",
          ),
          @help.Arg::option(
            "contact",
            help="Optional nonsecret email for issue.",
          ),
          @help.Arg::option(
            "credential",
            help="Limit revoke to one credential ID.",
          ),
          @help.Arg::option(
            "confirm",
            help="Run the reviewed revoke plan by ID.",
          ),
          @help.Arg::flag("reveal", help="List full contacts as owner."),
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
          #|Start an authenticated HTTP service on this machine and recover lost jobs. Each command requires a bearer credential even on loopback.
          #|
          #|Read {"serving":"http://127.0.0.1:7878"} from stdout and use the returned URL with --server. To serve a peer, issue its grant with --peer tailnet/node, then bind the exact self Tailscale IPv4 address. Use the full printed http://IP:port/tailnet/node with --server. Both ends require Tailscale status and whois agreement. Other binds give not_loopback. For listen_failed try 127.0.0.1:0. Request summaries go to stderr. SIGTERM drains active requests. See dockhand help api.
        ),
        args=[
          @help.Arg::option(
            "listen",
            help="Loopback or self Tailscale IPv4 and port. Use port 0 for a free port.",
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
/// Build the command manual once for argument parsing, help and serving.
priv struct Manual {
  help : @help.Help[Command]
  paths : Array[String]
  streams : Array[String]
}

///|
fn manual() -> Manual {
  let manual = @help.Help::new(
    @core.binary,
    text=(
      #|Dockhand diagnoses host health (CPU, memory, disk, pressure, processes and agents) and network paths on a Mac development host or Linux relay. This CLI's help is the complete manual: run dockhand doctor first, dockhand report for a one-shot host and network health snapshot, dockhand <command> --help before using a command, dockhand help onboard for installation and acceptance, dockhand help operations for diagnosing a slow host or network across machines and handoff, and dockhand help all for every command and topic.
      #|
      #|On a shared Mac run dockhand here status before display or installation. Over SSH use dockhand mac desktop status to inspect your own GUI session and local Screen Sharing evidence. See dockhand mac --help (or dockhand mac settings --help) for System Settings, TCC/Screen Recording checks and setup scope, and dockhand here --help for Screen Sharing login (`--login-once`) and optional lock-screen unlock (`--unlock-once`). Dockhand never auto-approves macOS privacy/TCC permissions (including Screen Recording), never clicks consent prompts or writes TCC.db, and uses Accessibility (`AXPress`) only for one Dock animation switch; `here screen` stays view-only after login or lock-screen unlock. Holder commands here, tools, proxy and back run locally under your login, outside the operator store and HTTP API. Put the command first. Use --help for its own approval and recovery steps. Failures give error and fix with exit 1. The internal back receive command carries binary data over SSH.
      #|
      #|Each machine owns its SQLite store under $XDG_DATA_HOME/dockhand/dockhand.db (default ~/.local/share/dockhand/dockhand.db). Opening it migrates it. A write uses a transaction. A dry run rolls back. Follow a db export cursor with changes --since.
      #|
      #|Local commands have owner access. For loopback HTTP, issue an operator credential locally, save it in the dockhand optokens profile as DOCKHAND_OPERATOR_TOKEN and start dockhand serve. Pass its printed URL with --server. The client reads the field from the injected environment or optokens get. For Tailscale see dockhand serve --help. Admin and user grants are scoped separately from diagnostic roles.
      #|
      #|{table:role}
      #|
      #|Use nonsecret names, job keys and email contacts. Writes and contact reveals are audited, including refusals. Unreadable or unauthenticated archives fail before a restore starts. Previews leave no audit row. Owners can inspect the append-only audit in db export under tables.audit. Revocation and irreversible job changes require a confirmed plan. Plans expire after ten minutes. Repeat on the same store with the same credential.
      #|
      #|Commands print one JSON object. Local proxy run and proxy exec pass through child output and exit status. See proxy --help for holder errors. Help and --version print text. Streams emit JSON events first. Serve prints its URL when ready. The internal job runner writes its result to SQLite. A refusal has error and faults, each with code, message and fix. The first code determines the nonzero exit.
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
      Legacy,
      Report,
      Ls,
      Inspect,
      Enroll,
      Unenroll,
      Environment,
      Mac,
      Network,
      Mapping,
      Migrate,
      User,
      Dev,
      Here,
      Tools,
      Back,
      Proxy,
      Rex,
      Service,
      RelayHost,
      Relay,
      Incidents,
      Changes,
      Db,
      Backup,
      Verify,
      Restore,
      Request,
      Preflight,
      Job,
      Operator,
      Serve,
      Help,
    ],
  )
  let help = manual
    .table("refusal", @core.Refusal::all())
    .table("role", @core.Role::all())
    .constant("FRESH_MS", @core.FRESH_MS)
    .constant("QUALITY_MS", @core.QUALITY_MS)
    .constant("TRANSFER_BYTES", @core.TRANSFER_BYTES)
    .constant("READ_MS", @service.READ_MS)
    .constant("PROBE_MS", @service.PROBE_MS)
    .constant("APP_SERVICES", @service.APP_SERVICES)
    .constant("SETUP_MS", @service.SETUP_MS)
    .constant("MAX_FILE", @core.MAX_FILE)
    .constant("SCHEMA", @core.migrations.length())
    .constant("BACKUP_VERSION", @core.BACKUP_VERSION)
    .constant("VERSION", @core.VERSION)
    .constant("TIMEOUT", @core.Answer::TimedOut(state="").exit_code().get())
    .topic(onboard_topic())
    .topic(operations_topic())
    .topic(paths_topic())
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
  let routes = help
    .paths(served=command => {
      !(command is (Serve | Help | Request | Here | Tools | Back | Proxy))
    })
    .filter(path => path.1 != "/job/run" && path.1 != "/service/run")
  let streams = routes
    .filter(path => @help.Command::help(path.0).stream())
    .map(path => path.1)
  let help = help.topic(
    @help.Topic::new(
      "api",
      @serve.api(@core.binary, routes.map(path => (path.1, path.2)), streams~) +
      (
        $|
        $|
        $|Send Authorization with Bearer and the operator token on each POST. Include "kind":"dockhand.request","version":\{@core.VERSION} beside command. The verb, positional fields and named options use the names from command help with underscores replacing hyphens. Use JSON booleans for flags and integers for timeouts. Omit global transport options, wait and the preflight timeout.
        $|
        $|Relay-host init sends provider, public_ip, peer, region and instance in "site". Use empty strings for unused fields. Other relay-host verbs can omit site. Send port as a string and evidence as the trial object.
        $|
        $|Relay requests group the listener fields in "route". For relay ls send "command":"relay","verb":"ls","route":{"id":"","public_ip":"","bind":"","to":"","reporter":"","node":"","system":"","access":"","pin":""}. Supply all nine strings, using empty strings for unused fields. The public option is public_ip. Keep confirm and dry_run at the top level.
        $|
        $|For example, POST /preflight with {"kind":"dockhand.request","version":\{@core.VERSION},"command":"preflight","key":"run-1","dry_run":true}.
      ),
    ),
  )
  { help, paths: routes.map(path => path.1), streams, }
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
fn local_holder(argv : Array[String]) -> Unit {
  @service.holder(argv[0], argv[1:].to_owned())
  finish(@core.Answer::usage("Check /usr/bin/python3 on the local Mac."))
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
  if argv is ["mac", "desktop" | "permission" | "settings", "--help" | "-h"] {
    return @output.markdown(manual().help.command_help("mac"))
  }
  if argv is ["mac", "desktop", "status"] {
    return finish(@service.mac_desktop())
  }
  if argv is ["mac", "settings", ..] {
    return finish(@service.mac_settings(argv[2:].to_owned()))
  }
  if argv is ["mac", "permission", ..] {
    return finish(@service.mac_permission(argv[2:].to_owned()))
  }
  if argv is ["here" | "tools" | "proxy", verb, ..] &&
    !(verb is ("--help" | "-h")) {
    return local_holder(argv)
  }
  let manual = manual()
  match manual.help.parse(argv, env=@env.get_env_vars()) {
    Answer(text) => @output.markdown(text)
    Refused(why) => finish(@core.Answer::usage(why))
    Run(Ls, args) => dispatch(Inventory(host=None), args)
    Run(Inspect, args) =>
      match (given(args, "host"), given(args, "incident")) {
        (Some(host), None) => dispatch(Inventory(host=Some(host)), args)
        (None, Some(id)) => dispatch(Incidents(id=Some(id)), args)
        _ =>
          finish(
            @core.Answer::usage("Use inspect HOST or inspect --incident ID."),
          )
      }
    Run(RelayHost, args) => {
      let evidence = match given(args, "evidence") {
        None => None
        Some(file) =>
          match @service.read_input(file) {
            Err(answer) => return finish(answer)
            Ok(data) => Some(data.stringify())
          }
      }
      dispatch(
        RelayHost({
          verb: value(args, "verb"),
          site: {
            provider: value(args, "provider"),
            public_ip: value(args, "public"),
            peer: value(args, "peer"),
            region: value(args, "region"),
            instance: value(args, "instance"),
          },
          port: value(args, "port"),
          source: value(args, "source"),
          evidence,
          confirm: given(args, "confirm"),
          dry_run: flag(args, "dry-run"),
        }),
        args,
      )
    }
    Run(Relay, args) =>
      dispatch(
        Relay(
          verb=value(args, "verb"),
          route={
            id: value(args, "id"),
            public_ip: value(args, "public"),
            bind: value(args, "bind"),
            to: value(args, "to"),
            system: value(args, "system"),
            node: value(args, "node"),
            reporter: value(args, "reporter"),
            access: value(args, "access"),
            pin: value(args, "pin"),
          },
          confirm=given(args, "confirm"),
          dry_run=flag(args, "dry-run"),
        ),
        args,
      )
    Run(Incidents, args) => dispatch(Incidents(id=None), args)
    Run(Mac, args) =>
      dispatch(
        Mac(
          verb=value(args, "verb"),
          name=given(args, "name"),
          confirm=given(args, "confirm"),
          dry_run=flag(args, "dry-run"),
        ),
        args,
      )
    Run(Mapping, args) =>
      dispatch(
        Mapping(
          verb=value(args, "verb"),
          node=value(args, "node"),
          port=given(args, "port"),
          psid=given(args, "psid"),
          confirm=given(args, "confirm"),
          dry_run=flag(args, "dry-run"),
        ),
        args,
      )
    Run(Here, _) => @output.markdown(manual.help.command_help("here"))
    Run(Tools, _) => @output.markdown(manual.help.command_help("tools"))
    Run(Back, args) => {
      guard argv[0] == "back" &&
        given(args, "server") is None &&
        given(args, "db") is None else {
        return finish(
          @core.Answer::usage(
            "Run dockhand back locally without --server or --db.",
          ),
        )
      }
      if argv.length() == 1 {
        @output.markdown(manual.help.command_help("back"))
      } else {
        local_holder(argv)
      }
    }
    Run(Proxy, _) => @output.markdown(manual.help.command_help("proxy"))
    Run(Dev, args) => {
      fn amount(key : String) {
        given(args, key).map(t => whole(t).unwrap_or(-1)).unwrap_or(0)
      }
      dispatch(
        Dev({
          verb: value(args, "verb"),
          name: value(args, "name"),
          templates: args.values.get("template").unwrap_or([]),
          pins: args.values.get("pin").unwrap_or([]),
          url: value(args, "url"),
          sha256: value(args, "sha256"),
          bytes: amount("bytes"),
          cents: amount("cents"),
          download: amount("download"),
          proxy: flag(args, "proxy"),
          dry_run: flag(args, "dry-run"),
          confirm: given(args, "confirm"),
        }),
        args,
      )
    }
    Run(Migrate, args) =>
      dispatch(
        Migrate({
          verb: value(args, "verb"),
          name: value(args, "name"),
          batch: value(args, "batch"),
          sha256: value(args, "sha256"),
          port_base: given(args, "port-base").map(t => whole(t).unwrap_or(0)),
          dry_run: flag(args, "dry-run"),
          confirm: given(args, "confirm"),
        }),
        args,
      )
    Run(User, args) =>
      dispatch(
        Account({
          verb: value(args, "verb"),
          name: value(args, "name"),
          port_base: given(args, "port-base").map(t => whole(t).unwrap_or(0)),
          keep_home: flag(args, "keep-home"),
          dry_run: flag(args, "dry-run"),
          confirm: given(args, "confirm"),
        }),
        args,
      )
    Run(Rex, args) =>
      dispatch(
        Rex(
          verb=value(args, "verb"),
          force=flag(args, "force"),
          confirm=given(args, "confirm"),
          dry_run=flag(args, "dry-run"),
        ),
        args,
      )
    Run(Service, args) if value(args, "verb") == "run" &&
      value(args, "server") != "" =>
      finish(
        @core.Answer::usage("The service runner is local. Remove --server."),
      )
    Run(Service, args) =>
      dispatch(
        Service(
          verb=value(args, "verb"),
          id=given(args, "id"),
          confirm=given(args, "confirm"),
          dry_run=flag(args, "dry-run"),
        ),
        args,
      )
    Run(Environment, args) =>
      dispatch(Environment(user=value(args, "user")), args)
    Run(Enroll | Unenroll as action, args) => {
      let duties = value(args, "duties")
      if action is Enroll && duties == "" {
        return finish(@core.Answer::usage("Specify --duties for enroll."))
      }
      dispatch(
        Manage({
          host: value(args, "host"),
          duties,
          reason: value(args, "reason"),
          revision: given(args, "if-revision"),
          confirm: given(args, "confirm"),
          dry_run: flag(args, "dry-run"),
        }),
        args,
      )
    }
    Run(Legacy, args) => dispatch(Legacy, args)
    Run(Report, args) => dispatch(Report, args)
    Run(Doctor, args) => dispatch(Doctor, args)
    Run(Network, args) => {
      let target = value(args, "target")
      let verb = value(args, "verb")
      for
        (owner, options) in [
          ("throughput", ["dry-run", "key", "confirm"]),
          ("diagnose", ["side", "relay-port"]),
          ("history", ["from-ms", "to-ms", "compare-ms", "view", "path"]),
        ] {
        if verb != owner &&
          options.any(k => flag(args, k) || given(args, k) is Some(_)) {
          return finish(
            @core.Answer::usage(
              "Use --\{options.join(", --")} with network \{owner}.",
            ),
          )
        }
      }
      let request : @core.Request = match verb {
        "throughput" =>
          Throughput(
            node=target,
            key=value(args, "key"),
            confirm=given(args, "confirm"),
            dry_run=flag(args, "dry-run"),
          )
        "history" => {
          fn timestamp(s : String) {
            @string.parse_int64(s[:], radix=10) catch {
              _ => -1L
            }
          }
          History({
            node: target,
            path: given(args, "path").unwrap_or("all"),
            view: given(args, "view").unwrap_or("raw"),
            from_ms: timestamp(value(args, "from-ms")),
            to_ms: timestamp(value(args, "to-ms")),
            compare_ms: given(args, "compare-ms").map(timestamp),
          })
        }
        "plan" =>
          match @service.read_input(target) {
            Err(answer) => return finish(answer)
            Ok(data) => Plan(paths=data.stringify())
          }
        "replay" =>
          match @service.read_request(target, replay=true) {
            Err(answer) => return finish(answer)
            Ok(request) => request
          }
        _ =>
          Diagnose(
            peer=target,
            side=given(args, "side").unwrap_or("a"),
            relay_port=given(args, "relay-port").map(raw => {
              whole(raw).unwrap_or(0)
            }),
          )
      }
      dispatch(request, args)
    }
    Run(Changes, args) => {
      let since = given(args, "since")
      let follow = flag(args, "follow")
      let change_kind = given(args, "kind")
      guard whole(value(args, "limit")) is Some(limit) else {
        return finish(@core.Answer::usage("Use a positive --limit."))
      }
      dispatch(Changes(since~, follow~, change_kind~, limit~), args)
    }
    Run(Db, args) => dispatch(Db(Export), args)
    Run(Backup, args) =>
      dispatch(
        Backup(host=given(args, "host"), rollback=given(args, "rollback")),
        args,
      )
    Run(Verify | Restore as action, args) =>
      match @service.read_input(value(args, "file")) {
        Err(answer) => finish(answer)
        Ok(data) => {
          let archive = data.stringify()
          dispatch(
            if action is Verify {
              Verify(archive~)
            } else {
              Restore(
                archive~,
                host=value(args, "host"),
                confirm=given(args, "confirm"),
                dry_run=flag(args, "dry-run"),
              )
            },
            args,
          )
        }
      }
    Run(Request, args) =>
      match @service.read_request(value(args, "file")) {
        Err(answer) => finish(answer)
        Ok(request) => dispatch(request, args)
      }
    Run(Preflight, args) => preflight(args)
    Run(Job, args) => job(args)
    Run(Operator, args) => operator(args)
    Run(Serve, args) => serve(manual, args)
    Run(Help, args) => help(manual.help, args)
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
    "" => @service.handle(request, caller=@core.here, db=store(args), version~)
    server => @service.call(server, request)
  }
}

///|
/// Answers `serve`: serves every command until sent SIGTERM or SIGINT, and
/// prints a refusal only when it cannot serve; once it listens it has
/// printed its first line itself.
async fn serve(manual : Manual, args : @argparse.Matches) -> Unit {
  @signal.set_global_cancellation_signals([SIGTERM, SIGINT])
  let refused = @service.serve(
    version~,
    value(args, "listen"),
    paths=manual.paths,
    streams=manual.streams,
    db=store(args),
  )
  if refused is Some(answer) {
    finish(answer)
  }
}

///|
/// Dispatch a decoded request from arguments or JSON. Print its answer
/// once and exit with its code. Job and change streams write the answer
/// themselves after their events, locally and through --server.
async fn dispatch(request : @core.Request, args : @argparse.Matches) -> Unit {
  guard request is (Job(_) | Changes(..)) else {
    return finish(carry(request, args))
  }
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
  match
    carry(
      Preflight(
        key=value(args, "key"),
        confirm=given(args, "confirm"),
        dry_run~,
      ),
      args,
    ) {
    Queued(job~, ..) if wait => dispatch(Job(Wait(id=job, timeout~)), args)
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
  let confirm = given(args, "confirm")
  if ((dry_run || confirm is Some(_)) && !(verb is ("cancel" | "resume"))) ||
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
    "cancel" => Cancel(id~, confirm~, dry_run~)
    _ => Resume(id~, confirm~, dry_run~)
  }
  dispatch(Job(verb), args)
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
  let grant : @core.Grant = {
    host: value(args, "host"),
    duties: value(args, "duties"),
    peer: value(args, "peer"),
  }
  if (
      action != "issue" &&
      (
        grant != @core.unscoped ||
        given(args, "role") != None ||
        given(args, "contact") != None
      )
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
        grant~,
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
  dispatch(Operator(verb), args)
}

///|
fn duties() -> @help.Arg {
  @help.Arg::option(
    "duties",
    help="Comma-separated subset of dev,relay,proxy,rex without duplicates.",
  )
}

///|
fn service_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "service",
    group="Run by the operator",
    text=(
      #|Manage the local or serving machine's user service. Viewers can read status and check tailscale or rex. Owners review each write. Use an absolute --db on the same store throughout.
      #|
      #|Run dockhand service install --dry-run. Omit --dry-run for plan, plan_id, plan_expires and confirm. Run the returned line with the same credential and transport. On plan_changed inspect status again. An install pins the build on the acting machine. Use one store per account. A launchd agent starts at GUI login. A systemd user service needs the user manager running at boot for unattended startup. The scheduler searches ~/.local/bin, Homebrew and system paths. It never starts Rex or changes Tailscale.
      #|
      #|A preview or result gives {"service":"install","manager":"systemd","changed":true,"before":"absent","after":"running","state":"stopped","previous_build":"","build":"…","revision":0,"policy":"approval","undo":["dockhand service uninstall"]}. State and revision describe the initial observation. Review undo lines like any write. Upgrade and removal discard the replaced build. Recovery retains evidence. Such changes and repairs that cannot recreate a fault return undo null and irreversible. A retry without --confirm gives changed false once applied.
      #|
      #|After installing a new CLI, run service upgrade on that machine. Policy idle_rollback requires no queued or running jobs and a runnable previous build. If activation fails Dockhand tries to restore that build. On job_failed check the user manager and service status. For a pending operation after interruption review the same command again.
      #|
      #|Status answers {"service":"status","manager":"launchd","desired":"running","state":"running","build":"…","pending":"","checks":[{"object":"rex","action":"status","failures":0,"due":60000,"job":"1","result":"running","paused":false}],"cursor":"3"}. State unknown means the manager could not be read. Due is Unix ms. Scheduled checks run as jobs with policy lossless. Read job follow with the job ID for service, action, result, failures, due, policy and job. The local run verb waits for work and writes results to the store until stopped. Service check rex returns {"service":"rex","result":"running"} immediately.
      #|
      #|Rex and Tailscale status jobs run every minute. Failures wait two then four minutes. A third consecutive failure pauses that check. After fixing the cause review service recover ID from incidents. It schedules one verification and an immediate network patrol when running. The independent patrol keeps sampling during backoff. See dockhand network --help. A changed recovery includes incident, object, action and previous_job. The incident stays open until a successful probe. No notifications are sent.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Service operation.",
        values=@core.service_verbs.iter().collect(),
      ),
      @help.Arg::positional(
        "id",
        required=false,
        help="For check use tailscale or rex. For recover use the incident ID.",
      ),
      @help.Arg::option("confirm", help="Reviewed plan ID."),
      @help.Arg::flag(
        "dry-run",
        help="Preview without saving a plan or changing the manager.",
      ),
    ],
  )
}

///|
fn rex_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "rex",
    group="Run by the operator",
    text=(
      #|Manage the default Rex server of the local or serving account. Owner only. Start with dockhand rex inspect. Each call is synchronous. Use one SQLite store per account. Run separately under each user, with rex, ps and lsof on PATH.
      #|
      #|ls returns {"rex":"ls","uid":501,"unit":false,"pin":"","pending":"","instances":[],"cursor":"0"}. Each instance has the observation fields below. Unit means the Dockhand user unit exists. Pin and pending are SHA-256 digests of the installed and proposed executable. An empty list means absent. Unknown evidence blocks changes.
      #|
      #|inspect gives those store fields and a single observation in place of instances. For example {"rex":"inspect","uid":501,"unit":true,"pin":"…","pending":"","cursor":"4","manager":"org.dockhand.rex","manager_pid":41,"pid":41,"socket":"verified","endpoint_hash":"…","instance":"…","host":"…","version":"1.0","network":"running","node":"…","pairing":"ready","sessions":["session:…"],"connections":1,"programs":[{"pid":42,"program":"sleep"}],"busy":true,"log_levels":["warning"],"cli_version":"1.0"}.
      #|
      #|Compare manager label and PID with the Unix socket owner. Instance identifies this process and host is the Rex host ID. Endpoint and embedded DNS name appear as SHA-256 fingerprints. A rename needs investigation. Pairing ready means embedded HTTPS is available. Only the account holder should run rex server tailscale login or rex server tailscale pair directly. Dockhand never returns login links or key material. Log levels include only recent errors and warnings, null if unreadable. Connections exclude the probe. A negative count means work is unknown.
      #|
      #|Run dockhand rex install --dry-run before taking over the desktop launchd job or starting a new user unit. macOS requires a GUI login and the intact signed Rex Server bundle. A PATH link to Contents/MacOS/rex works. For a legacy pin put the matching signed build on PATH and review repair. Linux requires a systemd user manager and a free default socket for first install. Upgrade takes the trusted rex already on PATH. Repair and restart reuse the pin. The unit requests session restoration and embedded Tailscale. Keep the desktop client closed during changes.
      #|
      #|Each write previews {"rex":"restart","uid":501,"changed":true,"force":false,"before":{},"previous_pin":"…","pin":"…","version":"1.0","revision":"1","undo":null,"irreversible":"…"}. Before holds the observation. Omit --dry-run for plan, plan_id, plan_expires and confirm. Review the interruption and run the returned line on the same store with the same credential. A plan runs once. Repeating an applied install, upgrade or repair returns changed false.
      #|
      #|Any session, program or connection triggers a short wait, then {"rex":"restart","changed":false,"result":"waiting","work":{}} with the observation. Retry when idle. Only --force plus confirmation of that exact observation permits interruption. No option overrides incomplete evidence. After plan_changed review again.
      #|
      #|Success adds result, after, sessions_restored and tasks_resumed. Verified means a new process passed identity, session and network checks. Login_required leaves a new node for the owner to authorize. A recovered session ID cannot establish that a task continued. Tasks_resumed stays null. Check the work itself before resubmitting.
      #|
      #|A stopped server's snapshot is copied beside it under dockhand-PLAN_ID. Protect these private backups like Rex data. Allow {const:READ_MS} ms per program. On job_failed the error names the step. Inspect again. Rolled_back means the previous service was retained or restored. Incomplete leaves pending intent, for example when a competing client acquired the socket. Resolve the conflict and review repair. No rollback can recreate a running process.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Rex operation.",
        values=@core.rex_verbs.iter().collect(),
      ),
      @help.Arg::flag(
        "force",
        help="Request a one-use review of interruption to observed work.",
      ),
      @help.Arg::option("confirm", help="Reviewed plan ID."),
      @help.Arg::flag("dry-run", help="Preview without saving or applying."),
    ],
  )
}

///|
fn mapping_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "mapping",
    group="Run by the operator",
    text=(
      #|Manage UDP leases on the local or serving machine. Owner only. Commands are synchronous. Use one store and scheduler per account. Start with dockhand mapping inspect tailscale or dockhand mapping inspect rex. Check dockhand service status. Install or upgrade the scheduler separately.
      #|
      #|For a new binding with no previous manager, try dockhand mapping handoff rex --dry-run. Omit --dry-run for plan, plan_id, plan_expires and confirm. Run the returned line on the same store with the same credential. If plan_changed review again. Handoff authorizes ongoing writes when the previous job is absent. Only a Dockhand-managed Rex server qualifies. Release with dockhand mapping release rex through the same review.
      #|
      #|## Rehearse a takeover
      #|
      #|Run dockhand legacy first. Work in isolation with a current scheduler, an independent way in and a saved copy of the old job. Use rex for this account or tailscale in the designated system operator's store. Assign one account and store per resource. Check other schedulers, custom names and boot loaders yourself. On Mac check orca-studio.rex-udp-relay in both user and GUI domains and orca-studio.tailscale-port-map in the system domain. Linux checks loaded units and unit files matching the same suffixes. No command here changes the old job.
      #|
      #|1. Run dockhand mapping inspect rex. With renewal disabled and the previous job present, preview dockhand mapping import rex --dry-run. Require one enabled finite UPnP mapping for the listener. Verify its external port and allocation with the old owner. A matching router entry cannot identify its writer. Review and confirm import while the old job remains in place. The imported object holds internal, external and gateway_hash. Port stays -1. Repeat inspect. To discard this stage review mapping release.
      #|2. Have the old owner pause just that job, drain it and prevent reloading. Keep its files outside watched locations. Wait for lease expiry. Run dockhand mapping handoff rex --dry-run without port options. Require legacy false, the same binding and gateway, no competing mapping and a running scheduler for this store. Review and confirm. On plan_changed recheck from inspect. If interrupted, disabled with imported still present means resume at this step. Enabled with imported means verify.
      #|3. Check dockhand mapping inspect rex for a fresh verified last.live and verified live at the approved port. Require continued renewal, no competing job and two-way payload evidence through network replay. Keep real acceptance pending until separately tested.
      #|4. On failure preview dockhand mapping release rex --dry-run, review and confirm. This waits for in-flight renewal, disables intent and clears imported and last. Recheck disabled, drain any surviving adapter and verify lease expiry independently before the old owner restores the saved job. Inspect again for legacy true and a renewed mapping. Retest traffic. Stop if either owner is uncertain.
      #|
      #|## Results
      #|
      #|The preview and result give {"mapping":"handoff","node":"rex","port":0,"revision":"0","changed":true,"undo":null,"irreversible":"…"}. Minus one disables renewal. Zero follows the IPv4 listener. A fixed external port follows internal changes after the previous lease expires. Use --psid only for a known 4:8:4 MAP-E allocation. Without a fixed port it selects the top allowed port. Release stops renewal. Router time and packets already forwarded cannot be restored. A repeated intent returns changed false.
      #|
      #|Inspect returns enabled, imported (null without an import), port, revision, cursor, due (Unix ms), failures, last (previous scheduler observation or null), reachable (always null) and live. Live reports pid, internal port, target external port, gateway, protocols, legacy job status and result. External and lease (seconds) describe a matching enabled target. Mappings lists all observed ports for this listener or null for incomplete enumeration. Scheduler events replace the gateway address with gateway_hash. Use changes --kind lease --since CURSOR to follow attempts. Check both ends with network replay after repair. An advertised port or mapping alone cannot establish reachability.
      #|
      #|For unavailable check Python 3.9 or later, route on macOS or ip on Linux, lsof and daemon visibility. For wrong_unit verify the installed scheduler uses this store. Missing means the router returned no entry for the queried external port. Verified means read back with the expected owner and a finite lease. For observing check the previous manager job. For conflict wait for expiry or choose another port. Only UPnP with verified finite leases supports maintenance. NAT-PMP and PCP probes are read-only.
    ),
    args=[
      @help.Arg::positional(
        "verb",
        help="Mapping operation.",
        values=@core.mapping_verbs.iter().collect(),
      ),
      @help.Arg::positional("node", help="tailscale or rex."),
      @help.Arg::option(
        "port",
        help="Handoff only. auto or an external UDP port from 1024 to 65535.",
      ),
      @help.Arg::option(
        "psid",
        help="Handoff only. Decimal MAP-E port set ID from 0 to 255.",
      ),
      @help.Arg::option("confirm", help="Reviewed plan ID."),
      @help.Arg::flag("dry-run", help="Preview without changing intent."),
    ],
  )
}
