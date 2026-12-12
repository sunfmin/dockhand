# Ship the POSIX builds through Factorium

Use the tap for signed macOS arm64 builds and the version tag from the same cut for Linux x86_64 and arm64. Keep Dockhand’s own copy of the tide-cli workflow because the Windows target assumes a runtime we lack. The job runner starts `/bin/sh` and reads `getconf _NPROCESSORS_ONLN`. The doctor splits PATH on colons.

With the diagnostic tools present and `getconf` absent, a preflight stayed queued despite an empty doctor report. Restoring `getconf` let it complete. To repeat, run `packaging/release.sh binary v0.1.0-check _build/check-bin` and `packaging/smoke.sh "$PWD/_build/check-bin/dockhand" 0.1.0-check`. Omit the getconf link in a temporary copy of the smoke script to reproduce the timeout.

In an offline upload trial, globbing the staging directory included a stray database in the checksums and upload arguments. Name the archives explicitly when publishing. Run `tests/release` to repeat the trial against a recording substitute for GitHub.
