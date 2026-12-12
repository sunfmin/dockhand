#!/usr/bin/env python3
"""Optional unprivileged rehearsal. Never emits a release receipt."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import subprocess as sp
import sys
import tempfile
import time


SUCCESS = "private foreground restart and cleanup passed, managed acceptance NOT RUN"


def check(ok):
    if not ok:
        raise ValueError()


def probe():
    check(os.getuid() != 0 and os.uname().sysname == "Darwin")
    version, digest = sys.argv[1:]
    with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
        home = Path(tmp)
        binary = home / "dockhand"
        binary.write_bytes(sys.stdin.buffer.read())
        check(hashlib.sha256(binary.read_bytes()).hexdigest() == digest)
        binary.chmod(0o700)
        env = dict(HOME=tmp, PATH=os.environ["PATH"])
        def run(*args):
            return sp.run(args, env=env, capture_output=True, timeout=20, cwd=tmp)
        check(run(binary, "--version").stdout.strip() == ("dockhand " + version).encode())
        print(version, digest, "verified", flush=True)
        check(run("dscl", ".", "-list", "/Users").returncode == 0)
        gui = run("launchctl", "print", f"gui/{os.getuid()}").returncode == 0
        system = any(os.access(p + "/rex", os.X_OK) for p in ("/opt/homebrew/bin", "/usr/local/bin"))
        print("directory readable, GUI", gui, "system Rex", system, flush=True)
        dry = run(binary, "user", "add", "dhtrial", "--port-base", "48900", "--dry-run")
        print("unprivileged add preview exit", dry.returncode, flush=True)
        check(dry.returncode == 18)
        # Never address the login account's socket or manager for a write.
        socket = home / "Library/Application Support/rex/server.sock"
        socket.parent.mkdir(parents=True)
        last = None
        for attempt in range(2):
            server = sp.Popen(["rex", "server", "run", "--listen", "unix://" + str(socket),
                               "--state-dir", tmp + "/state", "--restore"], cwd=tmp, env=env,
                              stdin=sp.DEVNULL, stdout=sp.DEVNULL, stderr=sp.DEVNULL)
            try:
                for _ in range(50):
                    if socket.is_socket():
                        break
                    time.sleep(.1)
                check(socket.is_socket() and server.poll() is None)
                if not attempt:
                    run("rex", "--server", "unix://" + str(socket), "--autostart=false",
                        "new", "--shell=none", "--", "/bin/sleep", "45").check_returncode()
                result = run(binary, "rex", "inspect")
                result.check_returncode()
                row = json.loads(result.stdout)
                print("candidate inspect socket", row["socket"], "PID matches", row["pid"] == server.pid,
                      "sessions", len(row["sessions"]), flush=True)
                check(row["pid"] == server.pid and row["socket"] == "verified" and
                      len(row["sessions"]) == 1 and row["instance"] and row["host"])
                if last:
                    check(last["pid"] != row["pid"] and last["instance"] != row["instance"] and
                          last["sessions"] == row["sessions"] and last["host"] == row["host"])
                last = row
            finally:
                server.terminate()
                server.wait(timeout=10)
    check(not home.exists())
    print(SUCCESS)


if __name__ == "__main__":
    if len(sys.argv) == 2 or sys.argv[2:3] == ["--expect"]:
        import shlex
        sys.dont_write_bytecode = True
        from accept import CONFIG, ssh
        path = Path(sys.argv[1]).resolve()
        version = sp.check_output([path, "--version"]).decode().strip().split()[1]
        target = json.loads((CONFIG / "hosts.json").read_text())["source"]
        data = path.read_bytes()
        cmd = shlex.join(["/usr/bin/python3", "-I", "-c", Path(__file__).read_text(),
                          version, sys.argv[3] if len(sys.argv) == 4 else hashlib.sha256(data).hexdigest()])
        start = time.monotonic()
        result = sp.run([*ssh(target), cmd], input=data, timeout=100, capture_output=True)
        lines = result.stdout.decode().splitlines()
        for item in lines:
            if item.startswith((version + " ", "directory readable", "unprivileged add",
                                "candidate inspect", "rehearsal failed", SUCCESS)):
                print(item)
        code = result.returncode or int(not lines or lines[-1] != SUCCESS)
        print("rehearsal exit", code, "seconds", round(time.monotonic()-start, 2))
        sys.exit(code)
    try:
        with open(Path.home() / ".dockhand-probe.lock", "a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            probe()
    except Exception as error:
        print("rehearsal failed", type(error).__name__, error.__traceback__.tb_lineno)
        sys.exit(1)
