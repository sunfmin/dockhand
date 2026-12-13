# Check offline at landing and compare separately

Factorium runs `scripts/fast`. After `tide-cli upgrade` (0.1.43, skeleton 22), generated `gate.sh` runs `truefit check` once. With 0.1.49 it finds 12 stand-ins under `tests/fake`, runs 31 cases and checks 70 promises. It owns discovery, cases, faults, inputs, sources, candidates and test references. See `truefit check --help`. No TLA+ model is declared.

Slimfit runs the native suite. Use only this gate’s complete passing log. Also run the offline release and trial fixtures. In a full clone with MoonBit and dependencies installed, `uv run --offline --no-project --python 3.13 truefit check` runs the suite itself. A parent https_proxy broke the lab at verified-input. Model the clean account environment at installer entry and test the actual env -i separately with fake sudo.

A child can run and give a wrong answer. Require the expected output and exit for each invocation in this run. Link each contract to a named test in an ADR promise. For field fixes pair each regression- case with a Retest line below or in its ADR. Check both directions.

## Evidence

Retest `truefit contract --real account` for `regression-nobody-and-target` on macOS 27.2.1 — not run. Both caller columns agreed. No visible nobody or mixed UID row. Replay ADR 0015 separately.

Retest `truefit contract --real account` for `regression-private-rex-missing-from-clean-path` on macOS 27.2.1 — agree. The caller found private Rex 1.0.1. The clean PATH had none. ADR 0022 covers launch separately.

Retest `truefit contract --real lsof` for `regression-one-loopback-listener` on macOS 27.2.1 — agree. Combined exit 1 retained a row. Separate exits were 0 with a row and 1 without.

Retest `truefit contract --real lsof` for `regression-one-system-backend` on macOS 27.2.1 — not run. Neither backend was visible. See ADR 0006.

Retest `truefit contract --real trial-ssh` for `regression-empty-stdout` on OpenSSH 10.5p1 — not run. A missing runner yielded empty stdout. Set DOCKHAND_TEST_SSH to an authorized disposable shell alias to compare empty output without running a trial.

Retest `truefit contract --real trial-ssh` for `regression-remote-exit` on OpenSSH 10.5p1 — not run. A remote exit of 19 previously appeared as zero. Compare the projected exit and output on that transport before trusting its status.

## Independent retests

Keep `truefit next --all` at idle. Stale real runs do not block landing, promotion or release (ADR 0023). Compare master nightly on authorized disposable hosts with `uv run --offline --no-project --python 3.13 truefit contract --real` and the registry’s prerequisites. Record differences and missing access honestly. Replay ADR 0013 for relay and ADR 0010 and ADR 0015 for permissions. Reads cannot verify writes.
