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
  (
    #|CREATE TABLE daemon (
    #|  id INTEGER PRIMARY KEY CHECK(id=1), desired TEXT NOT NULL,
    #|  build TEXT NOT NULL, pending TEXT NOT NULL, candidate TEXT NOT NULL, revision INTEGER NOT NULL
    #|);
    #|INSERT INTO daemon VALUES(1,'absent','','','',0);
    #|CREATE TABLE schedule (
    #|  object TEXT NOT NULL, action TEXT NOT NULL, failures INTEGER NOT NULL DEFAULT 0,
    #|  due INTEGER NOT NULL DEFAULT 0, job INTEGER, result TEXT NOT NULL DEFAULT 'unknown',
    #|  PRIMARY KEY(object,action)
    #|);
    #|INSERT INTO schedule(object,action) VALUES('tailscale','status'),('rex','status');
    #|CREATE TABLE incidents (
    #|  id INTEGER PRIMARY KEY, object TEXT NOT NULL, action TEXT NOT NULL,
    #|  opened INTEGER NOT NULL, resolved INTEGER, job INTEGER NOT NULL, reason TEXT NOT NULL
    #|);
    #|CREATE UNIQUE INDEX paused ON incidents(object,action) WHERE resolved IS NULL;
  ),
  (
    #|CREATE TABLE rex (
    #|  uid INTEGER PRIMARY KEY, pin TEXT NOT NULL DEFAULT '', host TEXT NOT NULL DEFAULT '',
    #|  node TEXT NOT NULL DEFAULT '', pending TEXT NOT NULL DEFAULT '', expected TEXT NOT NULL DEFAULT '',
    #|  revision INTEGER NOT NULL DEFAULT 0
    #|);
  ),
]
