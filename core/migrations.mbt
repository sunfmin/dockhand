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
    #|ALTER TABLE schedule ADD COLUMN probe_due INTEGER NOT NULL DEFAULT 0;
    #|ALTER TABLE schedule ADD COLUMN rotation INTEGER NOT NULL DEFAULT 0;
    #|INSERT INTO schedule(object,action) VALUES('network','patrol');
    #|CREATE TABLE transfers (
    #|  request_key TEXT PRIMARY KEY, node TEXT NOT NULL, at_ms INTEGER NOT NULL, state TEXT NOT NULL
    #|);
    #|CREATE INDEX transfer_time ON transfers(at_ms);
    #|CREATE TABLE samples (
    #|  at_ms INTEGER NOT NULL, node TEXT NOT NULL, metric TEXT NOT NULL,
    #|  path TEXT NOT NULL, state TEXT NOT NULL, samples INTEGER NOT NULL DEFAULT 1,
    #|  sent INTEGER NOT NULL, lost INTEGER NOT NULL, rtt_ms REAL,
    #|  bytes INTEGER, seconds REAL, detail TEXT, source TEXT NOT NULL,
    #|  PRIMARY KEY(source,node,metric)
    #|);
    #|CREATE INDEX sample_time ON samples(at_ms);
    #|CREATE TABLE hourly AS SELECT at_ms,node,metric,path,state,samples,sent,lost,
    #|  rtt_ms,bytes,seconds,0 AS events FROM samples WHERE 0;
    #|CREATE UNIQUE INDEX bucket ON hourly(at_ms,node,metric,path,state);
    #|CREATE TABLE network_events (
    #|  at_ms INTEGER NOT NULL, node TEXT NOT NULL, metric TEXT NOT NULL,
    #|  path TEXT NOT NULL, state TEXT NOT NULL
    #|);
    #|CREATE INDEX event_time ON network_events(at_ms);
    #|CREATE INDEX last_event ON network_events(node,metric,at_ms);
    #|-- changes() counts the event inserted by the immediately preceding
    #|-- statement in this trigger. Repeated readings still add to samples.
    #|CREATE TRIGGER summarize AFTER INSERT ON samples BEGIN
    #|  INSERT INTO network_events SELECT NEW.at_ms,NEW.node,NEW.metric,NEW.path,NEW.state
    #|  WHERE (SELECT path=NEW.path AND state=NEW.state FROM network_events
    #|    WHERE node=NEW.node AND metric=NEW.metric ORDER BY at_ms DESC,rowid DESC LIMIT 1) IS NOT 1;
    #|  INSERT INTO hourly VALUES(NEW.at_ms/3600000*3600000,NEW.node,NEW.metric,
    #|    NEW.path,NEW.state,1,NEW.sent,NEW.lost,NEW.rtt_ms,NEW.bytes,NEW.seconds,changes())
    #|  ON CONFLICT DO UPDATE SET events=events+excluded.events,samples=samples+1,sent=sent+NEW.sent,lost=lost+NEW.lost,
    #|    rtt_ms=coalesce(rtt_ms,0)+NEW.rtt_ms,bytes=coalesce(bytes,0)+NEW.bytes,
    #|    seconds=coalesce(seconds,0)+NEW.seconds;
    #|END;
  ),
  (
    #|CREATE TABLE rex (
    #|  uid INTEGER PRIMARY KEY, pin TEXT NOT NULL DEFAULT '', host TEXT NOT NULL DEFAULT '',
    #|  node TEXT NOT NULL DEFAULT '', pending TEXT NOT NULL DEFAULT '', expected TEXT NOT NULL DEFAULT '',
    #|  revision INTEGER NOT NULL DEFAULT 0
    #|);
  ),
  (
    #|CREATE TABLE relay (
    #|  id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL,
    #|  entries TEXT NOT NULL, pending TEXT NOT NULL
    #|);
    #|INSERT INTO relay VALUES(1,0,'[]','');
  ),
  (
    #|CREATE TABLE udp_leases (
    #| uid INTEGER NOT NULL, node TEXT NOT NULL, port INTEGER NOT NULL,
    #| tag TEXT NOT NULL, revision INTEGER NOT NULL, due INTEGER NOT NULL DEFAULT 0,
    #| failures INTEGER NOT NULL DEFAULT 0, last TEXT NOT NULL DEFAULT 'null',
    #| PRIMARY KEY(uid,node)
    #|);
  ),
  (
    #|CREATE TABLE accounts (
    #|  name TEXT PRIMARY KEY, base INTEGER UNIQUE NOT NULL, guid TEXT UNIQUE NOT NULL,
    #|  home_id TEXT NOT NULL DEFAULT '', state TEXT NOT NULL DEFAULT 'absent',
    #|  pending TEXT NOT NULL, revision INTEGER NOT NULL
    #|);
  ),
  "ALTER TABLE relay ADD COLUMN site TEXT NOT NULL DEFAULT '';",
  (
    #|CREATE TABLE templates (name TEXT PRIMARY KEY, pins TEXT NOT NULL);
    #|INSERT INTO templates VALUES
    #| ('base@1','["jq@1.7.1"]'),('agent@1','["jq@1.7.1","codex@0.80.0"]'),
    #| ('web@1','["jq@1.7.1","node@22.14.0"]'),('go@1','["go@1.24.0"]'),
    #| ('rust@1','["rustc@1.85.0","cargo@1.85.0"]'),('moonbit@1','["moon@0.1.20261207"]');
    #|CREATE TABLE packages (pin TEXT PRIMARY KEY, spec TEXT NOT NULL);
    #|CREATE TABLE development (
    #| name TEXT PRIMARY KEY REFERENCES accounts(name), revision INTEGER NOT NULL,
    #| desired TEXT NOT NULL, active TEXT NOT NULL, result TEXT NOT NULL
    #|);
  ),
  (
    #|ALTER TABLE accounts ADD COLUMN batch TEXT NOT NULL DEFAULT '';
    #|ALTER TABLE accounts ADD COLUMN checksum TEXT NOT NULL DEFAULT '';
    #|ALTER TABLE accounts ADD COLUMN phase TEXT NOT NULL DEFAULT '';
  ),
  "ALTER TABLE udp_leases ADD COLUMN imported TEXT NOT NULL DEFAULT 'null';",
]
