# Bind management to local intent and verified callers

Visibility grants no authority. A peer may report a different view, so its management state is unknown until the caller asks its service. Enrollment accepts only the current local node. The local store owner can clear retained intent after logout. A revision survives removal to distinguish an old preview from a later return to the same duties.

A delegated admin controls a named host and a set of duties. Replacement requires authority over both sets, including duties removed. A user sees only their own environment and Rex access. Existing diagnostic grants retain their separate permissions. An old admin grant has no scope, so the local owner must revoke and replace it.

## Peer evidence

On Tailscale 1.106.5 the peer's status ID matched the stable ID from a TCP address lookup. Repeat with `truefit contract --real tailscale` on an authorized observer. The contract compares these fields without printing addresses or identities.

External requests require both a credential bound to the peer and agreement between the socket address, local status and daemon lookup. The client pins the serving node before reading optokens. Start with numeric Tailscale IPv4. Dockhand owns the HTTP adapter so the authenticator receives the socket peer directly. Forwarding headers never grant authority.

## Review and recovery

A saved plan names the credential as well as the operator. Confirmation compares the affected state under SQLite's write lock. An explicit revision permits a reversible replacement without saving a plan. Irreversible operations require confirmation. Previews roll back. A management change and its audit evidence always commit together.

The audit records fixed reason categories, the object, prior and verified state, and the recovery action. It omits contact details, raw requests and bearer tokens. Recheck with the native tests of `cmd/main` and `service` using the pinned toolchain.
