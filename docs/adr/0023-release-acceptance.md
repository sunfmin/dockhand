# Accept the exact Mac binary before tagging

The operator asked to “用真机做 dockhand 各种功能的真实测试”, allowed “rex 服务器什么的重启” and accepted the full sequence with “都按照你的建议来吧”. The deployment constraint was “发版必须能连续无人值守运行”. Authorize the builder and disposable slots once.

The first tag starts Linux publication. The tap runs build again. Send the accepted bytes as a Git blob and bind its ID, SHA-256, promoted commit, version, fresh run and completed steps in a signed tag message. The tap retrieves those bytes before signing. Both publishers check the live tag, signer and age within the cut limit. A rerun needs another acceptance. A nightly observation cannot authorize publication.

## Deployment

Use a dedicated trusted builder with strict SSH host keys. Protect ~/.config/dockhand/release at 0700 and hosts.json at 0600 with source and destination SSH aliases. Register the builder's signer as an SSH signing key of the repository owner. Keep it outside worktrees, accessible only to trusted builds. Use separate SSH credentials restricted to the installed command.

Independently review and provision [the runner](../../packaging/trial.py) on two authorized physical Macs as /usr/local/libexec/dockhand-trial. Require a root-owned forced command, trusted tools, exclusive provisioning and a disposable test environment. Its root-owned /private/var/db/dockhand-trial needs mode 0711, an allowed signers file named allowed for principal cut, and device.json with role and machine (SHA-256 of the platform UUID). Reserve dhtrial and ports 48900–48999 outside permanent management.

Provide system Rex and the migration profile per ADR 0020. On source pin gui to the hash of the dedicated dhrestart directory UUID. Keep that standard GUI login paired with an idle Dockhand unit. On destination provision a protected holder command. Its enter and leave take the batch, establish authorized live test login and paired Rex, then drain and log out. Never automate personal pairing. ADR 0012 tests a private pin separately. This trial still requires a paired GUI restart.

Preserve both homes through withdrawal. A lost handoff keeps the source active until the next run verifies a clean destination. Retire only the new trial identities and discard their isolated state. On interruption reconcile under the same lock. Investigate any pending or foreign identity before reuse.

## Replay

An SSH command exiting 19 returned 0 to the caller. Recheck with `ssh "$alias" 'exit 19'`. Require positive readbacks through both cleanups. Run `tests/release` offline. For a nonpublishing trial on the promoted tip run `packaging/release.sh build "$tag" _build/trial` and `python3 packaging/accept.py test "$tag" "$(git rev-parse HEAD)" _build/trial/dockhand`. With only unprivileged access run `python3 packaging/probe.py _build/trial/dockhand` for private foreground evidence alone. Supply `--expect` with an incorrect digest to rehearse refusal.
