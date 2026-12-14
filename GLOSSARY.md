# Dockhand

Dockhand helps an operator check a development host or relay. It distinguishes what a node can reach from where its traffic went.

## Language

**Machine** — A physical host that may run several **nodes**, including a system node and one embedded in Rex.

**Serving machine** — The **machine** that receives an operator’s request and owns the management decisions it affects.

**Request** — A command decoded from arguments or versioned JSON. The CLI dispatches the same request locally or to the **serving machine**. Job and change requests can stream events before the final answer, which determines the exit code.

**Command manual** — The command descriptions that parse arguments and define which **requests** the **serving machine** accepts over HTTP. The server and `dockhand help api` use the same list of paths and its streaming subset. Local commands and internal runners stay off that list.

**Request contract** — The least role, audit requirement, preview status and eligibility for a stored job that the **serving machine** derives together from a decoded **request**. A preview keeps the underlying command’s role and audit classification but writes no audit row.

**Preflight** — A recorded check that the **serving machine** can start the programs it needs for network diagnostics and credential access. A repeat request with the same key refers to the same check.

**Node** — A Tailscale identity within one tailnet. Its display name and addresses may change.

**View** — The set of **nodes** visible to one source at one instant, or the reason that observation failed.

**Access path** — A way to address a **node** from a particular **view**. The **payload path** needs separate evidence.

**Directed flow** — Traffic from one node and transport endpoint to another. A system Tailscale node and an embedded Rex node on the same host have distinct identities.

**Candidate path** — A transport suggested by an advertisement, connection state or probe. It can differ from the **payload path**.

**Payload path** — The direct, UDP-forwarded or DERP transport observed carrying application bytes for a **directed flow** during a sampling interval.

**VPN detour** — A physical route through a VPN endpoint on the way to the observed transport destination. It can occur on any **payload path**.

**Enrollment** — The **serving machine** accepts responsibility for a set of duties on its own node. Discovering a peer says nothing about its enrollment.

**Duty** — A managed function such as development, relay, proxy or Rex. Several duties can share a node.

**Grant** — The authority associated with one operator credential on the **serving machine**. A remote grant identifies the calling node as well.

**Backup** — A portable snapshot of one **enrollment**. Restoring it assigns the saved **duties** to a confirmed local **node** and leaves **grants** in place.

**Patrol** — A recurring check of a **machine** and its current **view**. A missed patrol leaves a gap in the record.

**Probe path** — The route reported for a reply to one probe. It is a **candidate path** for application traffic.

**Relay entry** — A public UDP endpoint that forwards to one **node**. Several entries may offer **candidate paths** to the same node.

**Tool pin** — An executable name and an exact version. A package supplies a pin for one machine.

**Template revision** — An immutable named set of **tool pins**.

**Selection** — The **template revisions** requested for one account and its choice of personal proxy for downloads.

**Renewal handoff** — A reviewed transfer of responsibility for keeping a UDP mapping alive. Import records the observed binding while the previous manager still owns renewal. Release stops Dockhand renewal before the previous manager resumes.

**Personal proxy** — An account’s loopback HTTP forwarder. The holder chooses its upstream server from a subscription. Each managed listener and its control API require separate credentials.

**Proxy download** — A transfer through the holder’s verified listener. The **personal proxy** supplies curl options and passes any required credentials on standard input. If verification fails or recovery is pending, the installer reports the proxy offline and skips the transfer.

**Tool policy** — The holder’s default for a tool launched by `dockhand proxy exec`. An explicit `dockhand proxy run` requests the **personal proxy** regardless of this default.
