# Separate discovery, import and renewal

The setup scripts mix duties. A shared boot loader can start unrelated agents. The system mapping and the embedded Rex mapping have different owners. Keep a checklist per duty, including exclusions, gaps and the build answering on the target. Script revisions and independent workload results need evidence from the responsible operators. A successful local probe never approves retirement.

## Transfer

Rehearse with one designated store and operator per resource. Use the existing lease revision, plan, audit and account lock. Import only stages a binding with renewal disabled. Persist the external port, listener port and a digest of the gateway address. Lease lifetime changes across observations. An address digest detects route drift during review but cannot authenticate a router.

Wait for the previous operator to pause and drain the job and prevent reloading. A loaded job, an installed unit or unreadable manager blocks activation. Require the matching listener and gateway, a vacant port, complete enumeration and the running scheduler. Confirm again under the lease lock. Keep the scheduler checks from [UDP leases](0014-udp-leases.md). UPnP cannot exclude an uncooperative writer. Keep external coordination through release and lease expiry.

## Recovery evidence

In the isolated gateway, the external port differed from the socket port. Following the socket would have changed the published endpoint. Two matching rows gave no unique choice. A GUI lookup alone missed a background job loaded in the user domain. Check both launchd domains for Rex. Killing confirmation during the router read left the imported port visible with renewal disabled. A fresh process resumed the review. When the previous job returned, the schedulers observed without writing. After a failed read, release cleared intent before the old job resumed.

Recheck with `. scripts/moon-path && moon test --target native cmd/main/mapping_wbtest.mbt` and `moon test --target native cmd/main/legacy_wbtest.mbt`. These exercises leave fleet acceptance pending.
