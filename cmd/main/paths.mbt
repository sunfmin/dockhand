///|
fn paths_topic() -> @help.Topic {
  @help.Topic::new(
    "paths",
    (
      #|Plan one node's incoming UDP candidates on b from authorized observations.
      #|
      #|Run dockhand network plan - or POST /network/plan with the object under paths. A viewer can evaluate it offline. Dockhand reads the caller's input and makes no changes. Keep management intent in the relevant local stores. Use authenticated serve or local commands at each step. Never send credentials in this object.
      #|
      #|## Input
      #|
      #|Try this synthetic example with network plan only. Do not contact example addresses.
      #|
      #|```json
      #|{"kind":"dockhand.paths","version":1,"node":"system","a_port":4100,"b_port":5200,"target":"11.0.0.3:6200","now_ms":900000,"can_publish":true,"test_a":true,"test_b":true,"restart":"none","previous":[],"published":[],"published_ms":0,"restarted_ms":0,"failed":false,"entries":[{"name":"east","endpoint":"11.0.0.2:4002","forward":"existing","since_ms":1,"inbound_ms":880000,"history":[{"at_ms":880000,"rtt_ms":24}]}],"samples":[]}
      #|```
      #|
      #|Use separate inputs for system and rex and swap a and b to change the other receiver. Pin one pair of node identities, socket ports and one VPN for the entire experiment. Use synchronized Unix milliseconds. Set now_ms to the observation time and refresh it at each step. Use zero for missing receipts. Refusals cover unknown kinds, versions, fields, invalid listeners, mismatched flows and impossible times.
      #|
      #|target is b's verified public UDP endpoint. Each entry names a distinct public relay IP:port and short lowercase alias (letters, digits and hyphens, excluding path labels). Use relay inspect to check ownership, target and observed rules. Use existing for matching listeners, absent for a confirmed free listener you can create, denied for unavailable access and failed for a known outage. Use created exclusively for a successful new deployment by this operation. Record since_ms when the current target took effect. Keep created times distinct and preserve this status through rollback.
      #|
      #|Record inbound_ms after a correlated external UDP challenge reaches b through that listener and its reply returns. A matching rule alone proves nothing. Supply history in strictly increasing at_ms order, one attributed probe per attempt, rtt_ms from 0 to 60000 or -1 for loss. Generic network history rows marked relay lack an entry identity. Join with independent endpoint evidence before using them here.
      #|
      #|samples follows dockhand help observations with the entry name replacing udp. Include payload deltas and both physical VPN legs when available. test_a and test_b indicate permission to test from those sides. can_publish requires an authorized reversible endpoint publisher on b. If unavailable set false. restart is none for live updates. For a required Rex restart use idle only for verified idle work in dockhand rex inspect, otherwise busy or unknown.
      #|
      #|## Result and steps
      #|
      #|The example returns kind dockhand.path_plan, version 1, node system, preferred east, keep ["direct","east","derp"], advertised [], next {"action":"baseline","from":["a","b"]}, rollback [], evaluation, before, after and findings. preferred may be null. Tailscale chooses the actual transport. before and after are replay directions with entry names. Compare their paths and VPN events with advertised. Check findings for detours even after successful transfers.
      #|
      #|evaluation gives name, endpoint, state, sent, lost, score_ms (mean RTT plus a second times loss fraction, null without replies), fresh reply streak and recent_max_ms over up to two consecutive replies. Use the last {const:QUALITY_MS} ms since deployment. Require both inbound and probe evidence newer than {const:FRESH_MS} ms. Two misses mark an entry down. A healthy first choice yields to a challenger with a score and two recent replies at least a fifth better. Keep direct discovery and default DERP enabled throughout.
      #|
      #|Start previous with the ordered aliases of b's managed relay advertisements and keep it fixed. Follow next once, observe the result and replan. blocked reports missing permissions or a denied incumbent. retain needs no change. For deploy check the free listener at the named relay. For verify_inbound inspect and repeat the challenge and probes. For baseline and retest gather fresh attributed application payload from each missing side. Do not use ping success as proof.
      #|
      #|For publish use the caller's node API at b to compare expected and replace just those managed UDP endpoints with endpoints. Preserve everything else. No generic publisher is assumed. Read back published as ordered aliases and set published_ms. Keep the inbound receipt used for this decision and the history up to publication. Preserve the baseline from the preceding {const:FRESH_MS} ms. On restart inspect pending work first. Run the indicated command without force and record restarted_ms on verified replacement. Recheck sockets and target. Wait on active work. Repeat both directions after the last change. verified means payload was observed in both directions, including fallback.
      #|
      #|For command previews review --dry-run, omit it for the local plan and run its confirm line on the same machine. On interruption reconcile actual effects and pending work before resuming. Set failed true for a failed step, port drift or a retest timeout. On rollback follow rollback in order and stop at any failed check, missing authorization or wait. Restore the saved endpoints by comparison, reactivate with the guarded restart if required and verify the old service before removing created listeners. Recheck each listener's ownership and exact intent first. Never remove a pre-existing or repurposed listener. A restart cannot restore processes and removed NAT flows cannot be recovered.
    ),
  )
}
