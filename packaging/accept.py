#!/usr/bin/env python3
"""Coordinate an independent, signed trial on two authorized Macs."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import signal
import subprocess as sp
import sys
import time

CONFIG = Path.home() / ".config/dockhand/release"
STEPS = ("account", "suspend", "resume", "restart", "repair", "export",
         "import", "switch", "return", "withdraw", "destination-clean", "source-clean")
START = time.monotonic()


def require(value):
    if not value:
        raise ValueError()


def run(*args, data=b"", timeout=30):
    return sp.run(args, input=data, capture_output=True, check=True, timeout=timeout).stdout


def sha(data):
    return hashlib.sha256(data).hexdigest()


def sign(namespace, message):
    return run("ssh-keygen", "-Y", "sign", "-n", namespace, "-f", CONFIG / "signer",
               data=message)


def report(step, status):
    print(f"accept: {step} {status} {time.monotonic()-START:.2f}s", file=sys.stderr, flush=True)


def ssh(host):
    require(re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9_.-]*", host))
    return ["ssh", "-oBatchMode=yes", "-oStrictHostKeyChecking=yes", "-oConnectTimeout=8",
            "-oServerAliveInterval=5", "-oServerAliveCountMax=2", host]


class Device:
    def __init__(self, host):
        self.child = sp.Popen([*ssh(host), "/usr/local/libexec/dockhand-trial"],
                              stdin=sp.PIPE, stdout=sp.PIPE, stderr=sp.DEVNULL)

    def send(self, data):
        self.child.stdin.write(data)
        self.child.stdin.flush()

    def read(self):
        return json.loads(self.child.stdout.readline(1048576))

    def close(self):
        # EOF asks the installed runner to unwind even on a failed peer.
        try:
            self.child.stdin.close()
            require(self.child.wait(70) == 0)
        finally:
            if self.child.poll() is None:
                self.child.kill()
                self.child.wait()


def exercise(config, identity, binary):
    devices = {}
    passed = []

    def connect(role):
        if role in devices:
            return devices[role]
        host = config[role]
        device = devices[role] = Device(host)
        hello = device.read()
        if role == "source" and hello == {"recovery": "destination"}:
            # Destination sends its challenge only after reclaiming its slot.
            connect("destination")
            device.send(b"reconciled\n")
            hello = device.read()
        require(set(hello) == {"role", "challenge"} and hello["role"] == role and
                re.fullmatch("[0-9a-f]{64}", hello["challenge"]))
        require(run("git", "ls-remote", "origin", "refs/heads/master").decode().split()
                == [identity["head"], "refs/heads/master"])
        line = json.dumps(dict(identity, **hello, size=len(binary)), sort_keys=True).encode()
        device.send(line + b"\n" + base64.b64encode(sign("dockhand-trial", line)) + b"\n" + binary)
        require(device.read() == identity)
        report(role, "verified")
        return device

    step = "source"
    try:
        source = connect(step)
        source.send(b"start\n")
        for step in STEPS:
            peer = dest if step in ("import", "switch", "withdraw", "destination-clean") else source
            event = peer.read()
            require(event["step"] == step and event["run"] == identity["run"])
            if step == "export":
                require(sha(base64.b64decode(event["archive"], validate=True)) == event["digest"])
                step = "destination"
                dest = connect(step)
                source.send(b"handoff\n")
                require(source.read() == {"handoff": identity["run"]})
                dest.send(json.dumps(event).encode() + b"\n")
                step = "export"
            if step == "switch":
                source.send(b"return\n")
            if step == "return":
                dest.send(b"withdraw\n")
            if step == "destination-clean":
                source.send(b"finish\n")
            passed.append(step)
            report(step, "passed")
        step = "exit"
    except BaseException:
        report(step, "failed")
        for name in STEPS:
            if name not in passed and name != step:
                report(name, "unverified")
        raise
    finally:
        failures = []
        for role, device in reversed(list(devices.items())):
            try:
                device.close()
            except Exception:
                failures.append(role)
                report(role, "unclean exit")
        require(not failures)


def test(tag, head, path):
    binary = path.read_bytes()
    identity = dict(tag=tag, head=head, sha256=sha(binary), run=secrets.token_hex(16))
    print(json.dumps(identity), file=sys.stderr, flush=True)
    require(run(path, "--version").strip() == ("dockhand " + tag[1:]).encode())
    settings = CONFIG / "hosts.json"
    for file in (CONFIG, settings):
        require(not file.is_symlink() and file.stat().st_uid == os.getuid() and
                file.stat().st_mode & 0o077 == 0)
    config = json.loads(settings.read_text())
    exercise(config, identity, binary)
    require(sha(path.read_bytes()) == identity["sha256"] and
            run("git", "rev-parse", "HEAD").decode().strip() == head and
            not run("git", "status", "--porcelain"))


def interrupt(*_):
    raise InterruptedError()


if __name__ == "__main__":
    try:
        for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGALRM):
            signal.signal(sig, interrupt)
        signal.alarm(900)
        mode, tag, head, path = sys.argv[1:]
        require(mode == "test" and run("git", "rev-parse", "HEAD").decode().strip() == head
                and not run("git", "status", "--porcelain"))
        test(tag, head, Path(path))
    except Exception as error:
        report("refused", type(error).__name__)
        sys.exit(1)
