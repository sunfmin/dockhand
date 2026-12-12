# Keep scheduling and recovery local

A user manager restarts the scheduler. A launchd agent needs a GUI login. A Linux user manager can start at boot with lingering enabled. Neither needs a management connection. The native unit starts one pinned executable on one SQLite store. The store owns the schedule and every approval. A lock shared across stores serializes unit changes.

## Authority

Replaying a leased read is lossless. Tailscale and Rex status checks have no authority to restart either program. The owner reviews service changes. An upgrade also requires an idle queue and a runnable previous build. Stage the candidate separately and restore the old unit if activation fails. Keep a pending transition visible across interruption so an operator can repeat the review.

## Evidence

The scheduler reserves a job in the same transaction that selects due work. A committed job event is the checkpoint after an interrupted completion. Only a fresh successful check resolves an incident. The change stream carries the incident and cursor for an external reader. Dockhand sends no notifications.

The retry intervals are policy. They double after each failure until the third pauses that object and action. Replay the lease, concurrent boot and manager failure cases in isolation with `. scripts/moon-path && moon test --target native cmd/main/service_wbtest.mbt`.
