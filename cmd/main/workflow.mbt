///|
fn onboard_topic() -> @help.Topic {
  @help.Topic::new(
    "onboard",
    (
      #|Bring one Mac or Linux relay into service and resume after approval.
      #|
      #|Install the signed and notarized tap build on Mac or verify the Linux archive against its release checksums. Releases and installation use no test devices or personal logins. Verify access, pairing and rollback separately on each authorized host.
      #|
      #|Run one line at a time in a trusted local shell. Clear inherited DOCKHAND_SERVER for local work. Check the release and each command's --help first. Keep a separate console open. Use a private absolute DOCKHAND_DB per account. No shared store or controller is needed.
      #|
      #|```sh
      #|dockhand --version
      #|dockhand doctor
      #|dockhand ls
      #|```
      #|
      #|Read findings even on success. A relay can work without a local Rex server. If login or MDM approval is pending, return the host alias, step, responsible person, fix or next, and resume command. After approval run resume in the original context and refresh ls.
      #|
      #|Preview reviewed writes with --dry-run. With approval omit it, review the current plan and its undo or irreversible effects, then use its confirm line once on the issuing host, store and credential. After interruption or plan_changed inspect live state and pending work before replanning.
      #|
      #|On shared Macs check dockhand here status as the holder. Use here --help for Rex display, tools --help for private installs and proxy --help for personal routing. On the personal Mac see dockhand back --help and preview dockhand back setup PEER --dry-run for authorized return SSH after login. Run dockhand legacy for the separate verification and rollback checklist.
      #|
      #|## Mac desktop
      #|
      #|Set desk to the approved DNS label. An operator with Dockhand elsewhere can generate the preinstall script. Follow dockhand mac --help for Hexnode. Continue on the target Mac.
      #|
      #|```sh
      #|dockhand mac bootstrap "$desk"
      #|```
      #|
      #|Check as the intended GUI administrator. Preview system repairs from an authorized root console. Repeat after daemon startup for its firewall exception. Hand pending steps to the holder or MDM administrator.
      #|
      #|```sh
      #|dockhand mac check "$desk"
      #|dockhand mac apply "$desk" --dry-run
      #|```
      #|
      #|In the agent's session inspect Rex and the scheduler. Preview installs for absent or delegated services. Confirm separately. Follow dockhand rex --help for holder login and pairing. Recheck socket ownership, network and pairing, running service with no pending change and mac check ready on the expected host. Test new remote access independently.
      #|
      #|```sh
      #|dockhand rex inspect
      #|dockhand rex install --dry-run
      #|dockhand service status
      #|dockhand service install --dry-run
      #|```
      #|
      #|## Linux relay
      #|
      #|Follow dockhand relay-host --help for prerequisites and provider choice. For a new VMISS site set public to the verified public IPv4 and personal to the reference device's stable node ID. Review init once, then resume with check.
      #|
      #|```sh
      #|dockhand relay-host init --provider vmiss --public "$public" --peer "$personal" --dry-run
      #|dockhand relay-host check
      #|```
      #|
      #|Follow next for packages and owner approvals. Stop on identity mismatch. Require verified identity, working tools and approved forwarding before deployment. Check unknown capacity in the console and inspect existing listeners before proposing additions.
      #|
      #|```sh
      #|dockhand relay-host capacity
      #|dockhand relay ls
      #|```
      #|
      #|## Enrollment and acceptance
      #|
      #|On each machine verify the online self row against the intended tailnet and stable node ID out of band. Stop on mismatch. Set host to that exact tailnet/node pair and duties to the complete desired set (for example dev,rex on the Mac or relay on Linux). Inspect existing grants and duties. Enroll replaces local intent. Repeat inspect after confirmation and keep the revision-checked undo locally.
      #|
      #|```sh
      #|dockhand inspect "$host"
      #|dockhand enroll "$host" --duties "$duties" --reason setup --dry-run
      #|dockhand report
      #|dockhand incidents
      #|```
      #|
      #|Check report scope and times. Compare resource pressure, user and agent activity, permissions, versions and recovery with open incidents. Recheck missing evidence in the relevant account. Verify actual traffic both ways with dockhand help operations.
    ),
  )
}

///|
fn operations_topic() -> @help.Topic {
  @help.Topic::new(
    "operations",
    (
      #|Diagnose a slow host or network across machines, verify changes and hand off one machine at a time.
      #|
      #|## Establish the pair
      #|
      #|Run dockhand doctor, dockhand report and dockhand ls from each authorized observer. Run dockhand report first when a machine or its network feels slow: it checks CPU, memory, disk, pressure, per-user and agent processes, Rex, local network, history, relay and open incidents so you can separate host overload from a network bottleneck. Label results with observer, time and account. Keep the latest attempt per observer, including failures. Join by tailnet and stable node ID. Preserve separate system and embedded Rex identities even on one Mac. Require local attestation or explicit owner confirmation to associate them. A name, candidate address or missing sighting cannot do that.
      #|
      #|When dockhand serve is not running or no dockhand optokens profile is configured (or across disjoint networks), run dockhand locally on each authorized machine where it is installed (for example in an authorized local shell or SSH session) and combine the sanitized JSON outputs. For remote HTTP access read dockhand operator --help and dockhand serve --help: issue a least-privilege grant on the target for the calling peer, save the token directly in the caller’s dockhand optokens profile, bind serve to the verified Tailscale address and use the exact printed URL with --server. Verify both identities and stop on disagreement. Keep enrollment and plan approval on the responsible machine. Never include credentials in evidence.
      #|
      #|Set peer to the opposite node's unique ID in this view (the node component alone; by contrast, network throughput and network history take the full tailnet/node host ID from dockhand ls). Run the first line on a, reset peer and run the second on b. For a relay inspect the matching destination port as described by dockhand network --help. Both diagnose commands sample local status only without contacting the peer, so path stays unknown until replayed with attributed payload deltas; network history reads samples recorded by the local scheduler (check dockhand service status) and is empty when the scheduler is stopped. For an active upload test with iperf3 on both endpoints, see network throughput in dockhand network --help.
      #|
      #|```sh
      #|dockhand network diagnose "$peer"
      #|dockhand network diagnose "$peer" --side b
      #|```
      #|
      #|If only system Tailscale is visible, keep Rex unknown. Check dockhand rex inspect as the intended account, login and pairing, UDP bindings and dockhand mapping --help before considering a lease. Recheck with an authorized observer in the embedded node's network. Do not restart to fix visibility or infer payload from sockets, ping or a DERP advertisement.
      #|
      #|## Replay and retest
      #|
      #|Use dockhand help observations. Join the same pair on synchronized clocks using the replay pipeline in dockhand network --help. Collect independent application byte deltas and request outcomes per direction. Keep system and Rex flows apart. Compare failed requests, losses and latencies with network history. Missing intervals stay unknown.
      #|
      #|Try this offline Rex example. Both physical legs show a VPN detour even though the payload was direct. After approval the proxy owner can try a narrowly scoped DIRECT exception for the observed transport destination and keep the previous rule. Repeat the same workload with fresh attempt IDs, including the reverse flow. Here the second attempt shows bypass. Require fresh payload and successful requests both ways before accepting a repair. On regression restore the previous rule and repeat the checks.
      #|
      #|```sh
      #|dockhand network replay - <<'JSON'
      #|{"kind":"dockhand.observations","version":1,"start_ms":10,"end_ms":30,"hosts":[],"samples":[
      #|{"source":"a","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":1,"start_ms":10,"end_ms":20,"measure":"payload","path":"direct","value":100},
      #|{"source":"a","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":1,"start_ms":10,"end_ms":20,"measure":"to_vpn","path":"unknown","value":120},
      #|{"source":"relay","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":1,"start_ms":10,"end_ms":20,"measure":"from_vpn","path":"unknown","value":110},
      #|{"source":"a","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":2,"start_ms":20,"end_ms":30,"measure":"payload","path":"direct","value":100},
      #|{"source":"a","node":"rex","side":"a","a_port":4100,"b_port":5200,"id":2,"start_ms":20,"end_ms":30,"measure":"bypass","path":"unknown","value":110}]}
      #|JSON
      #|```
      #|
      #|## Add a relay without losing the old path
      #|
      #|Use dockhand help paths. Start with its offline example on stdin. For a live decision supply one receiver and one node per input, verified target and ordered prior advertisements. Replan from readbacks after each action. Swap the pair to change the reverse direction.
      #|
      #|```sh
      #|dockhand network plan -
      #|```
      #|
      #|On the named relay compare the proposed change with relay inspect and relay-host check. Follow dockhand relay --help for deployment and dockhand relay-host --help for cloud policy and per-port trials. Keep existing paths. Require inbound verification and a two-way baseline before the authorized publisher at b compares and replaces entries. Stop if blocked. Read back in order.
      #|
      #|For Rex activation use the affected account. Follow dockhand rex --help and the approval sequence in dockhand help onboard. Wait on busy or unknown work. Recheck idle before confirming without force. Compare identities and verify tasks independently after restart or rollback.
      #|
      #|```sh
      #|dockhand rex inspect
      #|dockhand rex restart --dry-run
      #|```
      #|
      #|Retest both ways after activation. Compare paths and VPN events with the baseline even on verified. On drift, timeout or failure set failed and replan. Follow rollback in order. Restore advertisements, reactivate under the same guard and prove the old path before removing owned listeners created in this attempt. Stop on conflict. Repeat payload tests.
      #|
      #|## Move an employee
      #|
      #|Check both Macs with dockhand user --help. Follow dockhand migrate --help from source export through destination verification. The caller transfers the reviewed ciphertext and verifies the digest. Reconcile pins with dockhand dev --help and require fresh login and Rex pairing. Redirect work after switch and check environment and workload. On failure route back to the intact source, drain the destination and review withdraw.
      #|
      #|## Audit and crew handoff
      #|
      #|Privately correlate tables.audit from db export with changes on that store, open incidents and service status. Repeat report and verify the affected workload.
      #|
      #|Give the crew director a redacted summary per host alias. Include the time window, readiness, pending owner actions, paths before and after, active work, verification, rollback status and a safe recheck command. Omit accounts, node IDs, addresses, credentials, logs and exports.
      #|
      #|As a worker, use `ringmaster ask` if you need a decision to proceed. When finished, report verified results and timing with `ringmaster done`. Leave running workers in place.
      #|
      #|Before assigning new work, the director verifies destination Rex access and runs `ringmaster doctor` and `ringmaster list` in the directing Rex pane. Start a second agent there with `ringmaster start`.
    ),
  )
}
