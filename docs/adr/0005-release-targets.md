# Ship the POSIX builds

Superseded by ADR 0033 for release coordination. The targets and checks below still apply.

Use the tap for signed macOS arm64 builds and the same tag for Linux x86_64 and arm64. Keep Dockhand’s own copy of the tide-cli workflow because the Windows target assumes a runtime we lack. The job runner starts `/bin/sh` and reads `getconf _NPROCESSORS_ONLN`. The doctor splits PATH on colons.

With the diagnostic tools present and `getconf` absent, a preflight stayed queued despite an empty doctor report. Restoring `getconf` let it complete. To repeat, run `packaging/release.sh binary v0.1.0-check _build/check-bin` and `packaging/smoke.sh "$PWD/_build/check-bin/dockhand" 0.1.0-check`. Omit the getconf link in a temporary copy of the smoke script to reproduce the timeout.

In an offline upload trial, globbing the staging directory included a stray database in the checksums and upload arguments. Name the archives explicitly when publishing. Run `tests/release` to repeat the trial against a recording substitute for GitHub.

On macOS, `nm -ap` showed absolute paths to the build tree in the runtime’s debug symbols. Strip debug information from the distribution copy before signing. To compare, run the binary build above and check `nm -ap _build/check-bin/dockhand` and `nm -ap _build/native/release/build/cmd/main/main.exe` for the home directory.

In a fresh shell a wrong archive digest prevented extraction but the following PATH export returned success. Chain the export to the verified copy so a caller can stop before host acceptance. Repeat both installer examples offline with `. scripts/moon-path && moon test --target native cmd/main/workflow_wbtest.mbt`. The test stages the native test binary behind a local tap substitute and inside a synthetic release archive.
