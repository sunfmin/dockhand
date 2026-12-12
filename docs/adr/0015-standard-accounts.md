# Retain homes across account retirement

An exact short name can be reused by a different identity. Bind each account to a generated directory UUID, a local UID and the device and inode of a private home. Reserve aligned blocks of 100 development ports using the existing relationship between UID and port base. Reject collisions instead of falling back to a shared block. The reservation coordinates assignments. It cannot prevent arbitrary local processes from binding ports.

## Activation

Use one protected management store per Mac. Only the owner can review or change an account. Stage the home before opening login and run setup as the target UID in a clean environment. Use external SSH authentication, a locked password and a standard staff account. Refuse admin membership and sudo access.

A private HOME and a clean environment produced a Rex Unix endpoint under that home with the space in Application Support encoded as %20. Recheck in a temporary home with `env -i HOME="$temp" PATH="$PATH" rex server start --socket-mode 0600 --json` and stop that isolated server with the same environment and `rex --autostart=false server stop`. Require that endpoint before opening the shell.

## Retirement

Require an idle UID before suspension or removal. Count both real and effective UIDs, including Rex itself. The holder drains sessions first. Suspension changes the login shell and keeps data in place. Removal requires a suspended record and explicit consent to keep the home. Take root ownership of the directory, recheck the identity and work, then delete only the directory record. Preserve all reservations.

SQLite records pending work before system changes. A retry requires fresh review and uses the same UUID and home. Replay failure and competing confirmation cases with `. scripts/moon-path && moon test --target native cmd/main/user_wbtest.mbt`. On Mac Bash 3.2, `/bin/bash -c 'set -e; [[ a == b ]]; echo continued'` printed continued. Give conditional checks explicit failure exits.
