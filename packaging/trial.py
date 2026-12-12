#!/usr/bin/python3 -I
"""Review and install separately on each dedicated Mac. Never run from a checkout."""
import base64
import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import secrets
import shutil
import signal
import subprocess as sp
import sys
import time

ROOT = Path("/private/var/db/dockhand-trial")
WORK = ROOT / "work"
BIN = WORK / "dockhand"
STATE = WORK / "private"
DB = STATE / "trial.db"
NAME = "dhtrial"
HOME = Path("/Users") / NAME
GUI = "dhrestart"
PATH = "/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin"
LABEL = "org.dockhand.rex"


def check(ok):
    if not ok:
        raise ValueError()


def sha(b):
    return hashlib.sha256(b).hexdigest()


def send(**fields):
    print(json.dumps(fields), flush=True)


def line():
    answer = sys.stdin.buffer.readline(1048576)
    check(answer.endswith(b"\n"))
    return answer[:-1]


def run(*args, user=None, data=b"", timeout=30):
    prefix = []
    if user:
        uid = run("id", "-u", user)
        check(int(uid) >= 500 and user in (GUI, NAME))
        if user == GUI:
            prefix = ["launchctl", "asuser", uid]
        prefix += ["sudo", "-n", "-u", "#" + uid, "/usr/bin/env", "-i", "PATH=" + PATH,
                   "HOME=/Users/" + user, "USER=" + user, "LOGNAME=" + user, "SHELL=/bin/zsh"]
    return sp.run([*prefix, *args], input=data, capture_output=True, timeout=timeout,
                  check=True, cwd="/", env=dict(PATH=PATH, HOME="/var/root",
                                               LC_ALL="C")).stdout.decode().strip()


def cli(*args, user=None):
    db = [] if user else ["--db", DB]
    return json.loads(run(BIN, *db, *args, user=user))


def review(*args, user=None, before=None):
    dry = cli(*args, "--dry-run", user=user)
    check(dry["changed"] is True and dry[args[0]] == args[1])
    if user:
        check(dry["force"] == ("--force" in args))
        check(all(before[k] == v for k, v in dry["before"].items()))
        check(dry["before"]["instance"] == before["instance"] and dry["pin"] == before["pin"])
    else:
        check(dry["name"] == NAME and dry["port_base"] == 48900 and dry["uid"] == 789)
        if "user" in dry:
            check(dry["home"] == str(HOME) and dry["busy"] is False)
            target = dict(add="active", resume="active", suspend="suspended", remove="removed")
            check(dry["target"] == target[dry["user"]])
            if dry["user"] == "add":
                check(dry["state"] == "absent")
            if before:
                check(dry["identity"] == before["identity"] and dry["home_id"] == before["home_id"])
    plan = cli(*args, user=user)
    check(json.loads(plan["plan"]) == dry and plan["plan_id"] and
          plan["plan_expires"] > time.time()*1000)
    done = cli(*args, "--confirm", plan["plan_id"], user=user)
    check(done["changed"] is True and done[args[0]] == args[1])
    return done


def inspect(state=None):
    row = cli("user", "inspect", NAME)
    check(row["name"] == NAME and row["uid"] == 789 and row["port_base"] == 48900 and
          row["port_end"] == 48999 and row["home"] == str(HOME) and row["identity"] and
          row["home_id"] and not row["pending"])
    if state:
        check(row["state"] == state)
    return row


def rex(user, *args):
    return run("rex", "--autostart=false", *args, user=user)


def observe(user, sessions=()):
    r = cli("rex", "inspect", user=user)
    check(r["uid"] == int(run("id", "-u", user)) and r["socket"] == "verified" and
          r["pid"] > 0 and r["host"] and r["instance"] and not r["pending"] and
          r["connections"] == 0 and r["sessions"] == list(sessions) and not r["programs"])
    socket = "/Users/" + user + "/Library/Application Support/rex/server.sock"
    check(run("stat", "-f", "%u:%Lp", socket, user=user) == f"{r['uid']}:600")
    if user == GUI:
        check(r["unit"] and r["manager"] == LABEL and r["pid"] == r["manager_pid"]
              and r["pin"] and r["pairing"] == "ready" and r["node"])
    return r


def wait_for(read):
    for _ in range(25):
        try:
            return read()
        except (ValueError, sp.CalledProcessError):
            time.sleep(.4)
    raise TimeoutError()


def idle():
    state = inspect("active")
    check(state["busy"] is False)
    return state


def drain():
    row = inspect("active")
    if row["busy"]:
        server = cli("rex", "inspect", user=NAME)
        if server["socket"] != "absent":
            check(not observe(NAME)["unit"])
            rex(NAME, "server", "stop")
    return wait_for(idle)


def same_server(old, new):
    check(all(old[k] == new[k] for k in ("host", "node", "pin", "endpoint_hash", "sessions")))
    check(old["pid"] != new["pid"] and old["instance"] != new["instance"])


def service(emit):
    before = observe(GUI)
    marker = STATE / "service"
    marker.write_text(json.dumps(before))
    sid = rex(GUI, "new", "--keep-open", "--shell=none", "--", "/usr/bin/true")
    check(re.fullmatch("session:[a-zA-Z0-9-]+", sid))
    (STATE / "session").write_text(sid)
    live = wait_for(lambda: observe(GUI, [sid]))
    check(live["instance"] == before["instance"])
    done = review("rex", "restart", "--force", user=GUI, before=live)
    after = observe(GUI, [sid])
    check(done["result"] == "verified" and done["sessions_restored"] is True and
          done["tasks_resumed"] is None and done["after"]["instance"] == after["instance"])
    same_server(live, after)
    emit("restart")
    rex(GUI, "kill", sid)
    old = wait_for(lambda: observe(GUI))
    check(old["instance"] == after["instance"])
    # Withdraw only the owned, idle launchd job. The pin and plist remain.
    run("launchctl", "bootout", f"gui/{old['uid']}/{LABEL}", user=GUI)
    def stopped():
        check(cli("rex", "inspect", user=GUI)["socket"] == "absent")
    wait_for(stopped)
    recover_service()
    same_server(old, observe(GUI))
    emit("repair")


def recover_service():
    marker = STATE / "service"
    if not marker.exists():
        return
    old = json.loads(marker.read_text())
    row = cli("rex", "inspect", user=GUI)
    if row["socket"] == "absent":
        check(row["pin"] == old["pin"] and row["unit"] and not row["manager"])
        check(review("rex", "repair", user=GUI, before=row)["result"] == "verified")
    if cli("rex", "inspect", user=GUI)["sessions"]:
        sid = (STATE / "session").read_text()
        check(observe(GUI, [sid])["host"] == old["host"])
        rex(GUI, "kill", sid)
    new = wait_for(lambda: observe(GUI))
    check(all(old[k] == new[k] for k in ("host", "node", "pin", "endpoint_hash")))
    marker.unlink()


def move(verb, batch, *extra):
    return ("migrate", verb, NAME, "--batch", batch, *extra)


def fixture(batch, write=False):
    # Open below the home only as the holder, never as root.
    return run("/usr/bin/python3", "-I", "-c", """
from pathlib import Path
import sys, os, hashlib
os.umask(0o077)
p = Path.home() / 'Projects' / 'trial'
if sys.argv[2] == 'new':
    p.parent.mkdir()
    with p.open('x') as f:
        f.write(sys.argv[1])
if p.is_symlink() or p.parent.is_symlink() or p.stat().st_mode & 0o777 != 0o600:
    sys.exit(1)
print(hashlib.sha256(p.read_bytes()).hexdigest())
""", batch, "new" if write else "read", user=NAME)


def source(batch, emit):
    made = create("user", "add", NAME, "--port-base", "48900")
    observe(NAME)
    emit("account")
    review("user", "suspend", NAME, before=drain())
    paused = inspect("suspended")
    check(not paused["busy"])
    emit("suspend")
    review("user", "resume", NAME, before=paused)
    resumed = inspect("active")
    check(all(made[k] == resumed[k] for k in ("identity", "home_id", "port_base")))
    observe(NAME)
    emit("resume")
    service(emit)
    digest = sha(batch.encode())
    check(fixture(batch, True) == digest)
    exported = review(*move("export", batch))
    hand = cli(*move("handoff", batch))
    archive = Path(str(DB) + "." + batch + ".home").read_bytes()
    check(hand["files"] == 1 and hand["sha256"] == exported["sha256"] == sha(archive))
    emit("export", digest=sha(archive), archive=base64.b64encode(archive).decode(),
         identity=sha(made["identity"].encode()), snapshot=hand["snapshot"])
    check(line() == b"handoff")
    # Keep the source active across a lost connection, until the
    # destination has positively reported that its test slot is clean.
    (STATE / "transferring").touch()
    send(handoff=batch)
    check(line() == b"return")
    check(inspect("active")["identity"] == made["identity"] and fixture(batch) == digest)
    observe(NAME)
    emit("return")
    check(line() == b"finish")
    (STATE / "transferring").unlink()


def destination(batch, emit):
    transfer = json.loads(line())
    archive = base64.b64decode(transfer["archive"], validate=True)
    check(transfer["run"] == batch and sha(archive) == transfer["digest"])
    with Path(str(DB) + "." + batch + ".home").open("xb") as f:
        f.write(archive)
    made = create(*move("prepare", batch, "--sha256", sha(archive), "--port-base", "48900"))
    check(sha(made["identity"].encode()) != transfer["identity"] and made["phase"] == "prepared")
    check(review(*move("import", batch))["phase"] == "imported")
    same = cli(*move("compare", batch))
    check(same["home_matches"] and same["templates_match"] and same["files"] == 1 and
          same["snapshot"] == transfer["snapshot"] and fixture(batch) == sha(batch.encode()))
    emit("import")
    (STATE / "login").touch()
    run(ROOT / "holder", "enter", batch, timeout=120)
    verified = cli(*move("verify", batch))
    check(verified["login"] == verified["rex"] == "verified")
    check(review(*move("switch", batch))["phase"] == "switched")
    check(inspect("active")["phase"] == "switched" and fixture(batch) == sha(batch.encode()))
    emit("switch")
    check(line() == b"withdraw")
    logout(batch)
    review(*move("withdraw", batch), before=drain())
    check(inspect("suspended")["phase"] == "imported")
    emit("withdraw")


def logout(batch):
    marker = STATE / "login"
    if marker.exists():
        run(ROOT / "holder", "leave", batch)
        marker.unlink()


def create(*args):
    check(not os.path.lexists(HOME))
    (STATE / "reserved").touch()
    result = review(*args)
    row = inspect("active")
    check(result["before"] == "absent" and result["identity"] == row["identity"])
    return row


def retire(batch):
    # Only this signed trial's fresh, private database can own this slot.
    # CLI checks directory UUID, UID, inode, account rights and both process UIDs.
    if not (STATE / "reserved").exists():
        return
    logout(batch)
    if cli_missing():
        check(not os.path.lexists(HOME))
        return
    # A lost answer can leave an in-flight local transition. Repeat only
    # the exact reserved operation through a new review, under the lock.
    if (STATE / "disposable").exists():
        check(not os.path.lexists(HOME) and NAME not in run("dscl", ".", "-list", "/Users").splitlines())
        return
    previous = cli("user", "inspect", NAME)
    pending = previous["pending"]
    if pending:
        check(previous["identity"] and pending in ("add", "suspend", "resume", "remove"))
        if pending == "add" and previous.get("batch"):
            check(previous["batch"] == batch)
            digest = sha(Path(str(DB) + "." + batch + ".home").read_bytes())
            review(*move("prepare", batch, "--sha256", digest, "--port-base", "48900"),
                   before=previous)
        else:
            flags = ["--keep-home"] if pending == "remove" else []
            review("user", pending, NAME, *flags, before=previous)
    row = inspect()
    if row["state"] == "active":
        if row.get("phase") == "switched":
            review(*move("withdraw", batch), before=drain())
        else:
            review("user", "suspend", NAME, before=drain())
        row = inspect("suspended")
    if row["state"] == "suspended":
        review("user", "remove", NAME, "--keep-home", before=row)
    removed = inspect("removed")
    st = HOME.lstat()
    check(not removed["busy"] and st.st_uid == 0 and HOME.is_dir() and not HOME.is_symlink()
          and removed["home_id"] == f"{st.st_dev}:{st.st_ino}" and st.st_dev == STATE.stat().st_dev)
    HOME.rename(STATE / "disposable")
    check(not os.path.lexists(HOME) and NAME not in run("dscl", ".", "-list", "/Users").splitlines())


def cli_missing():
    # A refused preview can leave an empty trial store. Never infer permission
    # to remove an existing directory record from a failed CLI call.
    import sqlite3
    if not DB.exists():
        return True
    with sqlite3.connect("file:" + str(DB) + "?mode=ro", uri=True) as db:
        return not db.execute("SELECT 1 FROM accounts WHERE name=?", (NAME,)).fetchone()


def cleanup():
    # The lock file outlives the workspace. Refuse any unrelated tree,
    # including a replacement introduced between two runs.
    st = WORK.lstat()
    check(not WORK.is_symlink() and st.st_uid == 0 and not st.st_mode & 0o022)
    slot = ROOT / "slot"
    check(slot.read_text() == f"{st.st_dev}:{st.st_ino}")
    check(not (STATE / "transferring").exists())
    if (STATE / "armed").exists():
        identity = json.loads((STATE / "armed").read_text())
        check(sha(BIN.read_bytes()) == identity["sha256"])
        try:
            recover_service()
        finally:
            retire(identity["run"])
        (STATE / "armed").unlink()
    check(shutil.rmtree.avoids_symlink_attacks)
    # Never descend into a mounted volume while disposing synthetic data.
    device = WORK.stat().st_dev
    for _, _, _, fd in os.fwalk(WORK):
        check(os.fstat(fd).st_dev == device)
    shutil.rmtree(WORK)
    check(not WORK.exists())
    slot.unlink()


def trial(role):
    challenge = secrets.token_hex(32)
    send(role=role, challenge=challenge)
    raw = line()
    signature = STATE / "signature"
    signature.write_bytes(base64.b64decode(line(), validate=True))
    run("ssh-keygen", "-Y", "verify", "-n", "dockhand-trial", "-I", "cut",
        "-f", ROOT / "allowed", "-s", signature, data=raw)
    identity = json.loads(raw)
    check(identity.pop("role") == role and identity.pop("challenge") == challenge)
    size = identity.pop("size")
    check(0 < size < 100000000 and re.fullmatch("[0-9a-f]{32}", identity["run"]))
    binary = sys.stdin.buffer.read(size)
    check(len(binary) == size and sha(binary) == identity["sha256"])
    BIN.write_bytes(binary)
    BIN.chmod(0o755)
    check(run(BIN, "--version") == "dockhand " + identity["tag"][1:])
    send(**identity)
    (STATE / "armed").write_text(json.dumps(identity))
    batch = identity["run"]
    def emit(step, **data):
        send(step=step, run=batch, **data)
    if role == "source":
        check(line() == b"start")
        source(batch, emit)
    else:
        destination(batch, emit)
    return batch


def interrupt(*_):
    raise InterruptedError()


def main():
    check(os.getuid() == 0 and platform.system() == "Darwin" and platform.machine() == "arm64")
    check(Path(__file__).resolve() == Path("/usr/local/libexec/dockhand-trial"))
    os.umask(0o077)
    paths = [ROOT, Path(__file__), ROOT / "allowed", ROOT / "device.json"]
    if (ROOT / "holder").exists():
        paths.append(ROOT / "holder")
    for path in paths:
        st = path.lstat()
        check(not path.is_symlink() and st.st_uid == 0 and not st.st_mode & 0o022)
    config = json.loads((ROOT / "device.json").read_text())
    role = config["role"]
    check(role in ("source", "destination"))
    machine = re.search(r'"IOPlatformUUID" = "([^"]+)"', run("ioreg", "-rd1", "-c", "IOPlatformExpertDevice"))
    check(sha(machine[1].encode()) == config["machine"])
    with (ROOT / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if role == "source":
            guid = run("dscl", ".", "-read", "/Users/" + GUI, "GeneratedUID").split()[-1]
            check(sha(guid.encode()) == config["gui"] and "80" not in run("id", "-G", GUI).split())
        if role == "destination":
            check((ROOT / "holder").is_file() and os.access(ROOT / "holder", os.X_OK))
        if WORK.exists():
            if role == "source" and (STATE / "transferring").exists():
                send(recovery="destination")
                check(line() == b"reconciled")
                (STATE / "transferring").unlink()
            cleanup()
        check(not os.path.lexists(HOME) and NAME not in run("dscl", ".", "-list", "/Users").splitlines())
        check(any(os.access(p + "/rex", os.X_OK) for p in ("/opt/homebrew/bin", "/usr/local/bin")))
        WORK.mkdir()
        st = WORK.lstat()
        (ROOT / "slot").write_text(f"{st.st_dev}:{st.st_ino}")
        WORK.chmod(0o711)
        STATE.mkdir()
        try:
            batch = trial(role)
        finally:
            signal.alarm(100)
            cleanup()
        send(step=role+"-clean", run=batch)


if __name__ == "__main__":
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGALRM):
        signal.signal(sig, interrupt)
    signal.alarm(720)
    main()
