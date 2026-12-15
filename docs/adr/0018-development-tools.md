# Activate a selection in the account home

A standard account can lack a writable global package manager. Resolve immutable template revisions to pins in SQLite. Identical pins share a package. Reject two versions for one executable before accessing the cache. Seed the six templates without trusting a particular distributor. The owner supplies an independently checked SHA256, length and optional public HTTPS location for a relocatable tar.gz per pin. This requires packaging by the operator but avoids running install scripts as root or maintaining a second configuration store.

## Transfer and authority

Require an active account and repeat its identity checks. Run probes and installation as the account UID in a clean environment. A verified cache hit costs zero transfer bytes. Add the declared bytes and estimated cents for the missing packages. Download only after review of a sufficient byte allowance. The allowance covers archive bodies. Transport overhead and actual billing are external.

The holder manages startup through dockhand proxy or retains their own listener. Never fall through to a direct download after a proxy failure. Run authentication and curl as the target UID. Supply managed credentials on stdin. Require a holder-owned listener even in the compatibility path. See [personal proxy](0025-personal-proxy.md).

## Recovery

Record desired pins by reference before changing files. Stage regular files in the private home and check versions using the executable. Switch the current link only after all pins verify. Retain installed versions for rollback. A null result after a confirmed write means to inspect live state and review the selection again. The revision and the observations bind that review. Report login separately from installation.

In the isolated account fixture, failing the Node transfer left the verified jq usable for retry even after removing the archive cache. An archive reporting 1.80 for a 1.8 pin passed a prefix comparison but failed exact version comparison, leaving the previous selection active. Recheck both with `. scripts/moon-path && moon test --target native cmd/main/dev_wbtest.mbt`. The fixture uses tiny local archives, a fake directory service, a loopback stand-in and a transfer recorder.

## Personal tools

A holder has no authority over catalog pins. Share the archive reader and verified cache, with a separate link per personal executable and independent manager homes. Require an explicit manager transfer allowance because a manager resolves its own dependencies and the archive byte budget cannot bound those transfers. Retain the previous folder for reactivation. Homebrew has a shared prefix within the account, so its in-place package upgrades require a holder backup. Apply the same write sandbox to administrator and standard logins.

In the disposable home, a corrupt response followed by a valid retry took two transfers. A cached rollback added none. An incompatible dependency prevented the formula upgrade. Replay with `. scripts/moon-path && moon test --target native service/holder_wbtest.mbt`. Verify private prefix relocation, mirrors and app upgrades independently on a disposable Mac.
