# Keep intent on the machine that acts on it

A caller may combine observations from different machines. Sharing a writable inventory would let a disconnected caller mistake an old observation for permission. Dockhand keeps intent in local SQLite. A preflight key, job and change cursor commit together, so a retry can find a job even if the submitting process stopped before launching its runner.

Tide’s queue starts its own transaction. To avoid two commits, the service inserts the queue row inside the intent transaction. Check that insertion against the generated queue schema when upgrading Tide. Each operator name identifies a live grant. A repeat issue returns its ID without disclosing the token again.

Six simultaneous first opens exposed SQLite code 5 during initialization despite the busy timeout. The service retries a locked open with bounded backoff before dispatch. Retrying the whole request could repeat an action. Reproduce with `. scripts/moon-path && moon test --target native cmd/main -f 'concurrent first*'`.
