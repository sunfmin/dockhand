# Release Dockhand with sendoff

Supersedes the release steps in ADR 0005 and ADR 0023. The Linux archives can be public before the Mac build finishes. Deleting the tag on a tap failure could break a published release. Sendoff checks both repositories for signs of publication before removing a failed release’s tag.

A release requires the owner’s explicit request. Run `sendoff plan dockhand`. Review the commits, version, order and any refusals, then run `sendoff run <plan id>`. Resume an interrupted release with the same id.

The gate runs `sendoff check` against `packaging/release.sh build vX.Y.Z OUT` offline. Every build takes its toolchain from `scripts/moon-path`. It keeps the pair the gate exported and otherwise asks MoonBit’s channel, so a build outside the gate reads the network. The build stamps the tag version without editing `moon.mod`. Sendoff pushes the annotated tag and dispatches the tap’s workflow. The tap has the same build run and the macOS arm64 binary signed and notarized, then publishes both the archive and the formula. Sendoff verifies the signed archive and local installation.

The tag starts [Dockhand’s Linux workflow](../../.github/workflows/release.yml). It publishes the x86_64 and arm64 archives and `SHA256SUMS` to the GitHub release. This workflow and the tap’s signer each check the commit behind the tag against origin’s master.

Sendoff looks for a push run named `release vX.Y.Z` while watching the tap. The tap can finish first. Before reporting success, confirm that the Linux run’s `publish` job succeeded in Actions. Use `gh run view <run id> --log-failed` to inspect a failure.
