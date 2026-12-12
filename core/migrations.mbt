///|
/// The store's migration steps, in order: step `n` takes it from
/// `user_version` `n - 1` to `n`, each in a transaction of its own, run as
/// the store is opened (`tide-cli help database`). Only ever appended: a
/// released step is never edited, since stores past it never run it again.
/// The runtime keeps its own tables, `changes` and `store_config`, beside
/// these.
pub let migrations : Array[String] = [
  (
    #|CREATE TABLE preflight (
    #|  request_key TEXT PRIMARY KEY,
    #|  job INTEGER NOT NULL UNIQUE
    #|);
  ),
  (
    #|CREATE TABLE management (
    #|  host TEXT PRIMARY KEY,
    #|  duties TEXT NOT NULL,
    #|  revision INTEGER NOT NULL
    #|);
  ),
  (
    #|CREATE TABLE grants (
    #|  credential TEXT PRIMARY KEY,
    #|  host TEXT NOT NULL,
    #|  duties TEXT NOT NULL,
    #|  peer TEXT NOT NULL
    #|);
  ),
  (
    #|CREATE TABLE rollbacks (
    #|  plan TEXT PRIMARY KEY,
    #|  archive TEXT NOT NULL
    #|);
  ),
]
