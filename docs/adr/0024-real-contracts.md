# Check stand-ins at landing and compare them on the host

Run contracts and promises on landing. Compare master nightly on an authorized Mac. ADR 0023 supersedes the earlier requirement to repeat this before release. Capture a real discrepancy as a case before fixing it.

## Landing

Truefit 0.1.43 accepts an empty registry and counts a broken wrapper as run. Its next command reports debt with exit zero and can start real tools. Use Factorium's fast command for workers and landings. It checks the glob against the registry, runs the generated gate and checks the wrappers' answers. The promise step reads the same passing Slimfit test log. Standalone it reruns the suite in a full clone.

Put program substitutes under the registered glob in truefit.toml. Keep data builders such as tests/make-package outside. Link a contract and named test to the relevant ADR promise. For a field fix name the case with the regression- prefix and add a Retest line as below. The gate checks both directions. Report missing prerequisites and retry there before claiming verification.

When tide-cli upgrade supplies truefit check, compare its help and dry run. Replace the temporary promise and inventory steps it covers in the same change. Keep answer and retest checks until covered. Leave gate.sh generated.

## Evidence

Retest `truefit contract --real account` for `regression-nobody-and-target` on macOS 27.2.1 — not run. Both caller columns agreed. No visible nobody or mixed UID row. Replay ADR 0015 separately.

Retest `truefit contract --real account` for `regression-private-rex-missing-from-clean-path` on macOS 27.2.1 — agree. The caller found private Rex 1.0.1. The clean PATH had none. ADR 0022 covers launch separately.

Retest `truefit contract --real lsof` for `regression-one-loopback-listener` on macOS 27.2.1 — agree. Combined exit 1 retained a row. Separate exits were 0 with a row and 1 without.

Retest `truefit contract --real lsof` for `regression-one-system-backend` on macOS 27.2.1 — not run. Neither backend was visible. See ADR 0006.

Retest `truefit contract --real trial-ssh` for `regression-empty-stdout` on OpenSSH 10.5p1 — not run. A missing runner yielded empty stdout. Set DOCKHAND_TEST_SSH to an authorized disposable shell alias to compare empty output without running a trial.

Retest `truefit contract --real trial-ssh` for `regression-remote-exit` on OpenSSH 10.5p1 — not run. A remote exit of 19 previously appeared as zero. Compare the projected exit and output on that transport before trusting its status.

## Independent retests

Run `uv run --no-project --offline --python 3.13 truefit contract --real` in disposable copies on authorized hosts. Keep versioned differences for review. Avoid daily date commits. Use the registry's needs for GUI, Linux and test cloud reads. Run the relay lab in ADR 0013. Check access and account changes separately under ADR 0010 and ADR 0015 on disposable systems. A read does not verify writes or permissions.
