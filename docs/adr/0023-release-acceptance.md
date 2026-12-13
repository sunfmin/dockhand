# Separate release checks from authorized Mac trials

On 2026-12-13 Felix clarified “发版不应该依赖真机测试”. A missing Mac runner returned empty output and stopped an otherwise buildable cut. The earlier requirement to sign a trial receipt and transfer the tested binary also blocked both publishers. Keep the requested full Mac exercise independent of landing, promotion, release and installation.

Only the promoted Dockhand commit can supply the live release tag to either workflow. Factorium chooses the version after the offline gate. The cut reruns native tests, builds and pushes that commit. It rechecks the tag on dispatch. The tap builds from the tag on its main workflow, checks version and arm64, then signs and notarizes as in ADR 0005. Linux publishes only archives matching the digests from the two smoke-tested builds. Run `tests/release` for the offline replay.

## Deployment

Use a dedicated trusted builder with strict SSH host keys. Protect ~/.config/dockhand/release at 0700 and hosts.json at 0600 with source and destination SSH aliases. Keep the trial signer outside worktrees. Provision its public key directly on the two test devices. No GitHub key registration is needed. Use separate SSH credentials restricted to the installed command.

Independently review and provision [the runner](../../packaging/trial.py) on two authorized physical Macs as /usr/local/libexec/dockhand-trial. Require a root-owned forced command, trusted tools, exclusive provisioning and a disposable test environment. Its root-owned /private/var/db/dockhand-trial needs mode 0711, an allowed signers file named allowed for principal cut, and device.json with role and machine (SHA-256 of the platform UUID). Reserve dhtrial and ports 48900–48999 outside permanent management.

Provide system Rex and the migration profile per ADR 0020. On source pin gui to the hash of the dedicated dhrestart directory UUID. Keep that standard GUI login paired with an idle Dockhand unit. On destination provision a protected holder command. Its enter and leave take the batch, establish authorized live test login and paired Rex, then drain and log out. Never automate personal pairing. ADR 0012 tests a private pin separately. This trial still requires a paired GUI restart.

Preserve both homes through withdrawal. A lost handoff keeps the source active until the next run verifies a clean destination. Retire only the new trial identities and discard their isolated state. On interruption reconcile under the same lock. Investigate any pending or foreign identity before reuse.

## Replay

An SSH command exiting 19 returned 0 to the caller. Recheck with `ssh "$alias" 'exit 19'`. Require positive readbacks through both cleanups. For a nonpublishing trial on the promoted tip run `packaging/release.sh build "$tag" _build/trial` and `python3 packaging/accept.py test "$tag" "$(git rev-parse HEAD)" _build/trial/dockhand`. With only unprivileged access run `python3 packaging/probe.py _build/trial/dockhand` for private foreground evidence alone. Supply `--expect` with an incorrect digest to rehearse refusal.
