///|
fn onboard_topic() -> @help.Topic {
  @help.Topic::new(
    "onboard",
    (
      #|Bring one Mac or Linux relay into service and resume after approval.
      #|
      #|Run one line at a time in a trusted local shell. Check the installed release, read dockhand --help and each command's --help first. Clear any inherited DOCKHAND_SERVER for local work. Keep a separate console open. Use an absolute private DOCKHAND_DB per acting account. Each machine keeps its intent in its own SQLite store. No controller or shared settings file is needed.
      #|
      #|```sh
      #|dockhand --version
      #|dockhand doctor
      #|dockhand ls
      #|```
      #|
      #|Check findings even on success. Repair missing tools for the intended duties. A relay can work without a local Rex server. A logged-out view is a checkpoint. Return the host alias, pending step, responsible person, fix and resume command to the caller. After login or MDM approval run resume in the original context and refresh ls.
      #|
      #|For reviewed writes start with --dry-run. Compare before, after and undo or irreversible effects. With approval repeat without --dry-run, review the actual plan and use its confirm line once with the same owner, machine and store. Check the command and target before running any returned line. On interruption or plan_changed read live state and pending work again. Never carry confirmations between hosts.
      #|
      #|## Mac desktop
      #|
      #|Set desk to the approved DNS label. Before installation an operator with Dockhand elsewhere can generate the standalone script. Follow dockhand mac --help for Hexnode, the system daemon and preview. Run the remaining steps on the Mac.
      #|
      #|```sh
      #|dockhand mac bootstrap "$desk"
      #|```
      #|
      #|Check as the intended GUI administrator. For system repairs preview as authorized root with a trusted PATH. Repeat the preview after daemon startup to review its firewall exception. Keep existing access while the holder completes console login and verifies a separate SSH session. Let MDM handle managed settings. For full_disk generate the current profile on this Mac, approve in Hexnode and check live screen grants separately. Recheck after updates.
      #|
      #|```sh
      #|dockhand mac check "$desk"
      #|dockhand mac apply "$desk" --dry-run
      #|```
      #|
      #|In the agent's GUI session inspect Rex and the scheduler. Preview first installs only for absent or explicitly delegated services. Confirm each separately, then inspect again. For login_required the holder logs in and pairs directly as described by dockhand rex --help. Check socket ownership, embedded network and HTTPS readiness. Require service state running, no pending change and mac check ready with the expected host. Test a fresh remote session and screen control independently.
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
      #|Use a stable root-owned installation and protected store. For a new VMISS site set public to its verified public IPv4 and personal to another untagged personal device's stable node ID. For Lighthouse use the provider fields from dockhand relay-host --help. Review init once, then return to check on that store.
      #|
      #|```sh
      #|dockhand relay-host init --provider vmiss --public "$public" --peer "$personal" --dry-run
      #|dockhand relay-host check
      #|```
      #|
      #|Review missing packages and the signed repository before using install. Follow next at the console for personal login or device approval. Stop on unverified or review_preferences. Check the reference user, tags and routing without resetting a live daemon. Require verified identity, working tools and separately approved forwarding before deploying. Check capacity and billing manually for unknown readings. Inspect existing owners, ports and pending operations before changing a listener.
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
      #|Check report scope and times, CPU, memory, disk, users, agents, accounts, permissions, versions, recovery and unresolved incidents. Review Rex, network, history and relay together. Follow reason and fix for missing evidence. Repeat in the relevant user context. Before handoff verify real traffic both ways with dockhand help operations. A healthy login alone cannot establish delivery.
    ),
  )
}

///|
fn operations_topic() -> @help.Topic {
  @help.Topic::new(
    "operations",
    (
      #|Diagnose across networks, verify changes and hand off one machine at a time.
      #|
      #|## Establish the pair
      #|
      #|Run dockhand doctor and dockhand ls from each authorized observer. Label results with observer, time and account. Keep the latest attempt per observer, including failures. Join by tailnet and stable node ID. Preserve separate system and embedded Rex identities even on one Mac. Require local attestation or explicit owner confirmation to associate them. A name, candidate address or missing sighting cannot do that.
      #|
      #|For remote access read dockhand operator --help and dockhand serve --help. Issue a least-privilege grant on the target for the calling peer and put the token directly into the caller’s dockhand optokens profile. Bind serve to the verified Tailscale address. Use the exact printed URL with --server and verify both identities. Stop on disagreement. For disjoint networks use separately authorized local callers. Exchange sanitized evidence through the caller. Keep enrollment and plan approval on the responsible machine. Never include credentials in evidence.
      #|
      #|Set peer to the opposite node's unique ID in this view (the node component alone). Run the first line on a, reset peer and run the second on b. For a relay inspect the matching destination port as described by dockhand network --help.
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
      #|At the named relay review the proposed deployment against relay inspect and relay-host check. Follow dockhand relay --help for ownership and dockhand relay-host --help for source-limited cloud policy and per-port replacement trials. Preserve the old relay, direct discovery and default DERP. Verify inbound replies, attributed probes and a two-way baseline. Only an authorized publisher at b can compare and replace the managed entries. Stop if blocked. Verify ordered readback.
      #|
      #|If Rex activation is necessary, inspect again in the affected account. Follow the review steps in dockhand help onboard. Wait on sessions, clients, descendants or incomplete evidence. Confirm only after an idle readback and approval. On failure inspect again for rolled-back or incomplete work before retrying. Compare the new instance, socket, host, node, sessions and live tasks. A restored session cannot prove task continuity.
      #|
      #|```sh
      #|dockhand rex inspect
      #|dockhand rex restart --dry-run
      #|```
      #|
      #|Retest both ways after activation. Compare actual paths and VPN events with the baseline even on verified. On a failed step, drift or timeout set failed in the updated input and replan. Follow rollback in order. Restore prior advertisements, reactivate under the same guard and prove the old path before removing owned listeners created in this attempt. Stop on conflict. Recheck relay inventory and repeat payload tests. Review any firewall cleanup separately.
      #|
      #|## Move an employee
      #|
      #|Use dockhand user --help and dockhand migrate --help for the exact sequence. Freeze edits and review portable files on the source Mac. Preserve the source. Export and hand off encrypted data with a fresh batch key in optokens on both Macs. The caller copies the ciphertext and verifies its digest. Prepare a fresh identity on the destination, import, compare and reconcile pins with dockhand dev --help. Resume the same batch after interruption if data still matches. Have the holder log in and pair Rex anew. Verify before switch, redirect callers and check environment and work. On failure return callers to the source, drain the destination and review withdraw. Retain both homes.
      #|
      #|## Audit and Factorium
      #|
      #|Keep db export private. As owner inspect tables.audit for actor, request and outcome. Follow changes from that store's cursor. On cursor_expired take another snapshot. Inspect open incidents and service status before reviewing recovery. Repeat report and verify the affected workload.
      #|
      #|Hand the Factorium operator a redacted summary per alias with time window, readiness, pending owner actions, before and after paths, active work, decision, verification and rollback status. Include a safe local recheck command. Omit accounts, node IDs, addresses, credentials, raw logs and exports. On an assigned worker use factorium worker comment --help to record acceptance and timing. Keep workers on the known-good host. Have the operator check factorium doctor and factorium workers on both sides and verify the destination’s Rex access before assigning new work. Dockhand does not move running workers.
    ),
  )
}
