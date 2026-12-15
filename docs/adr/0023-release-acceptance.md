# Separate release checks from Mac trials

On 2026-12-13 Felix clarified “发版不应该依赖真机测试”. A missing Mac runner returned empty output and stopped a cut. Requiring a signed trial receipt and tested blob also blocked both publishers. Keep device tests independent of landing, promotion, release and installation.

Only a promoted Dockhand commit can supply the live release tag to either workflow. Promoted means on origin’s master, at its tip or behind it, as master moves on while a release waits for a runner. After the offline gate, Factorium chooses the version. The cut’s step repeats native tests and builds that commit. Its wait, off Factorium’s heavy queue, pushes the tag and waits for the tap’s run, so a runner GitHub lacks holds no other work up. A wait ended by TERM never leaves its tag without a run to publish it. The tap’s main workflow builds from that tag, checks version and arm64, signs and notarizes per ADR 0005. Linux publishes only archives matching the digests from the two smoke-tested builds. Replay with `tests/release`.

## Trial deployment

Use a trusted builder with strict SSH host keys and credentials restricted to the installed command. Protect ~/.config/dockhand/release at 0700 and its hosts.json at 0600 with source and destination SSH aliases. Keep signer there for trial challenges. No GitHub key registration is needed.

Review and install [the runner](../../packaging/trial.py) on two authorized disposable Macs as /usr/local/libexec/dockhand-trial. Require a root-owned forced command, trusted tools and exclusive provisioning. Root-owned /private/var/db/dockhand-trial needs mode 0711, the signer public key in allowed for principal cut, and device.json with role and machine (SHA-256 of platform UUID). Reserve dhtrial and ports 48900–48999 outside permanent management.

Provide system Rex and the ADR 0020 migration profile. On source pin gui to the hash of the dedicated dhrestart directory UUID. Keep that standard GUI login paired with an idle Dockhand unit for managed restart. On destination provision a protected holder command. Its enter and leave take the batch, establish authorized test login and paired Rex, then drain and log out. Never automate personal pairing.

Preserve both homes through withdrawal. A lost handoff keeps the source active until the next run verifies a clean destination. Retire only the new trial identities and discard their isolated state. Reconcile under the same lock. Investigate pending or foreign identities before reuse.

## Replay

Never count a missing or invalid device response as a pass. Require readbacks through both cleanups. Run `tests/trial` offline. The coordinator reports role, stage and elapsed time. Exit 2 means a missing prerequisite, 1 a failed check and 0 a complete pass.

On the clean promoted tip run `packaging/release.sh build "$tag" _build/trial` then `python3 packaging/accept.py test "$tag" "$(git rev-parse HEAD)" _build/trial/dockhand`. Repeat for a fresh run. For unprivileged private foreground evidence use `python3 packaging/probe.py _build/trial/dockhand`. Supply `--expect` with an incorrect digest to rehearse refusal.
