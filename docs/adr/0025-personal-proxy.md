# Keep the forwarding decision with the account holder

Only the holder starts the personal proxy. Derive the port block from the directory UID as in ADR 0015. Check the generated UUID, private home identity and standard account again at launch. The aggregate read uses only directory and process observations. Never read another account’s configuration as root.

## Trust and recovery

Use the standalone binary from the current ADR 0018 selection. Copy it into a private directory after checking the installation digest. This detects drift within the holder’s trust boundary. The holder can already change their own files. There is no root store access or second distributor. Read the subscription with optokens and construct fresh configuration from allowed scalar fields. Ignore subscription routing and listeners. Flatten group references to real nodes so that no selector can choose direct for an external destination.

Verify both listener owners and independent authentication before accepting a start. An HTTP CONNECT acknowledgement can precede the upstream connection. Separate that local check from HTTPS reachability. Persist the chosen order and turn off mihomo selection caching. During updates keep the old slot until the replacement works. Record the old and candidate states before changing launchd. A pending journal blocks use until recovery. For ADR 0021 handoff, park the original plist only after its job exits. Recover by unloading the known replacement before returning the plist and matching the old loaded state.

## Command scope

Explicit run takes priority over tool policy. Use exec to apply the policy. Only trusted clients and descendants that support the environment convention are in scope. Keep local, private and tailnet destinations direct in mihomo too. Never pass the password to curl on its command line. Serial trials bound bandwidth and avoid another listener. Check the current node first and rank by the lower of the two throughputs. Recheck a winner and restore the previous route on failure.

## Replay

Run `. scripts/moon-path && moon test --target native service/proxy_wbtest.mbt` and `moon test --target native cmd/main/dev_wbtest.mbt`. Repeat `truefit contract --real mihomo` with an approved binary in an authorized disposable account. Use two isolated standard accounts, synthetic subscriptions and controlled sources. Follow `dockhand proxy --help` to exercise both managers, disconnect, log back in and check explicit stop across login. Test the other UID against both ports, changed identities and occupied ports. Interrupt start, update and takeover and run recover. Check downloaded bytes, bypass and redacted output before considering retirement.
