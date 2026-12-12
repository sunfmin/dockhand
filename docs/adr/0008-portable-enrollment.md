# Back up one enrollment at a time

A database copy would carry identities in change history, jobs, plans and grants. Even a disconnected store can retain several enrollments. Take one named enrollment per backup and require a choice when several remain. Only duties, source revision, cursor and format metadata travel inside the encrypted snapshot.

Use [Fernet](https://github.com/fernet/spec/blob/master/Spec.md) with the pinned crypto library and a dedicated optokens field. The caller saves the JSON answer, verifies it before replacing an earlier copy and arranges replication. A truncated answer fails authentication. Keep the corresponding key in optokens for the lifetime of the copies.

Restore requires a fresh local identity check and a review bound to the archive and destination revision. Rebuild in memory with the store migrations and check the result before applying duties. Keep revisions local so old undo commands stay stale. The encrypted rollback copy, audit and change commit together. Reproduce with `. scripts/moon-path && moon test --target native cmd/main/backup_wbtest.mbt`.

A writer holding BEGIN IMMEDIATE blocked a backup at the normal migration lock beyond five seconds. Set PRAGMA query_only for a current schema. With the writer still open the backup saw the prior duties, then the new duties after commit. Repeat with `. scripts/moon-path && moon test --target native service -f 'online backup*'`.
