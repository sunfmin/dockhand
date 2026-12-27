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


class Problem(Exception):
    """Only fixed diagnostic strings may cross the reporting boundary."""


class Unavailable(Problem):
    """A prerequisite is absent. There is no test result for this device."""


def require(value, reason):
    if not value:
        raise Problem(reason)


def run(*args, data=b""):
    return sp.run(args, input=data, capture_output=True, check=True, timeout=30).stdout


def sha(data):
    return hashlib.sha256(data).hexdigest()


def report(stage, status):
    print(f"trial {stage} {status} ({time.monotonic()-START:.2f}s)", file=sys.stderr, flush=True)


def failure(stage, error):
    if isinstance(error, Unavailable):
        report(stage, f"not run — {error}")
        return 2
    if isinstance(error, Problem):
        reason = str(error)
    elif isinstance(error, (sp.TimeoutExpired, TimeoutError)):
        reason = "deadline exceeded"
    elif isinstance(error, sp.CalledProcessError):
        reason = f"command exited {error.returncode}"
    elif isinstance(error, InterruptedError):
        reason = "interrupted"
    elif isinstance(error, BrokenPipeError):
        reason = "SSH channel closed"
    else:
        reason = type(error).__name__
    report(stage, f"failed — {reason}")
    return 1


def protected(path):
    try:
        st = path.lstat()
    except FileNotFoundError:
        raise Unavailable(f"missing {path.name}")
    require(not path.is_symlink() and st.st_uid == os.getuid() and not st.st_mode & 0o077,
            f"unsafe permissions or owner on {path.name}")


def hosts(*roles):
    settings = CONFIG / "hosts.json"
    if not CONFIG.exists():
        raise Unavailable("missing trial configuration directory")
    protected(CONFIG)
    protected(settings)
    try:
        config = json.loads(settings.read_text())
    except ValueError:
        raise Problem("invalid hosts.json")
    require(isinstance(config, dict), "expected a hosts.json object")
    for role in roles:
        if not config.get(role):
            raise Unavailable(f"missing {role} device in hosts.json")
        check_alias(config[role], role)
    return config


def check_alias(host, role):
    require(isinstance(host, str) and re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9_.-]*", host),
            f"invalid {role} SSH alias")


def ssh(host):
    check_alias(host, "test")
    return ["ssh", "-oBatchMode=yes", "-oStrictHostKeyChecking=yes", "-oConnectTimeout=8",
            "-oServerAliveInterval=5", "-oServerAliveCountMax=2", host]


def empty_response(code):
    if code == 255:
        raise Unavailable("SSH connection unavailable (exit 255, empty stdout)")
    if code == 127:
        raise Unavailable("remote command missing (exit 127, empty stdout)")
    raise Problem(f"empty stdout (exit {code})")


class Device:
    def __init__(self, host):
        self.child = sp.Popen([*ssh(host), "/usr/local/libexec/dockhand-trial"],
                              stdin=sp.PIPE, stdout=sp.PIPE, stderr=sp.DEVNULL)

    def send(self, data):
        self.child.stdin.write(data)
        self.child.stdin.flush()

    def read(self):
        line = self.child.stdout.readline(1048576)
        if not line:
            empty_response(self.child.wait(10))
        require(line.strip(), "empty response")
        require(line.endswith(b"\n"), "truncated or oversized response")
        try:
            row = json.loads(line)
        except ValueError:
            raise Problem("invalid JSON response")
        require(isinstance(row, dict), "expected a JSON object")
        return row

    def close(self):
        # EOF asks the installed runner to unwind even on a failed peer.
        try:
            self.child.stdin.close()
            code = self.child.wait(70)
            require(code == 0, f"SSH exited {code}")
            require(not self.child.stdout.read(1), "unexpected trailing response")
        finally:
            if self.child.poll() is None:
                self.child.kill()
                self.child.wait()


def test(tag, head, path):
    devices = {}
    passed = []
    stage = "candidate"

    def connect(role):
        nonlocal stage
        if role in devices:
            return devices[role]
        stage = role + " hello"
        device = devices[role] = Device(config[role])
        hello = device.read()
        if role == "source" and hello == {"recovery": "destination"}:
            # Destination sends its challenge only after reclaiming its slot.
            connect("destination")
            stage = "source recovery"
            device.send(b"reconciled\n")
            hello = device.read()
        require(set(hello) == {"role", "challenge"} and hello["role"] == role and
                isinstance(hello["challenge"], str) and re.fullmatch("[0-9a-f]{64}", hello["challenge"]),
                "invalid role or challenge")
        stage = role + " master check"
        require(run("git", "ls-remote", "--refs", "origin", "refs/heads/master").decode().split()
                == [head, "refs/heads/master"], "candidate is not the tip of origin/master")
        stage = role + " signing"
        signer = CONFIG / "signer"
        protected(signer)
        line = json.dumps(dict(identity, **hello, size=len(binary)), sort_keys=True).encode()
        signature = run("ssh-keygen", "-Y", "sign", "-n", "dockhand-trial", "-f", signer, data=line)
        stage = role + " identity"
        device.send(line + b"\n" + base64.b64encode(signature) + b"\n" + binary)
        require(device.read() == identity, "candidate or run mismatch")
        report(role, "verified")
        return device

    def check_checkout():
        require(run("git", "rev-parse", "HEAD").decode().strip() == head
                and not run("git", "status", "--porcelain"), "wrong or dirty checkout")

    result = 0
    try:
        require(re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?", tag), "invalid version")
        check_checkout()
        binary = path.read_bytes()
        identity = dict(tag=tag, head=head, sha256=sha(binary), run=secrets.token_hex(16))
        require(run(path, "--version").strip() == ("dockhand " + tag[1:]).encode(), "wrong version")
        print(json.dumps(identity), file=sys.stderr, flush=True)
        stage = "configuration"
        config = hosts("source", "destination")
        require(config["source"] != config["destination"], "devices need distinct aliases")
        source = connect("source")
        stage = "source start"
        source.send(b"start\n")
        for step in STEPS:
            role = "destination" if step in ("import", "switch", "withdraw", "destination-clean") else "source"
            stage = role + " " + step
            event = devices[role].read()
            require(event.get("step") == step and event.get("run") == identity["run"],
                    "wrong step or run")
            if step == "export":
                require(set(event) == {"step", "run", "archive", "digest", "identity", "snapshot"}
                        and all(isinstance(value, str) and value for value in event.values()),
                        "invalid export response")
                try:
                    archive = base64.b64decode(event["archive"], validate=True)
                except ValueError:
                    raise Problem("invalid archive encoding")
                require(sha(archive) == event["digest"], "archive digest mismatch")
                dest = connect("destination")
                stage = "source handoff"
                source.send(b"handoff\n")
                require(source.read() == {"handoff": identity["run"]}, "wrong handoff")
                dest.send(json.dumps(event).encode() + b"\n")
            else:
                require(set(event) == {"step", "run"}, "unexpected response fields")
            if step == "switch":
                source.send(b"return\n")
            if step == "return":
                dest.send(b"withdraw\n")
            if step == "destination-clean":
                source.send(b"finish\n")
            passed.append(step)
            report(step, "passed")
        stage = "candidate recheck"
        require(sha(path.read_bytes()) == identity["sha256"], "candidate changed")
        check_checkout()
    except Exception as error:
        result = failure(stage, error)
        for name in STEPS:
            if name not in passed and stage.split()[-1] != name:
                report(name, "not run")
    finally:
        for role, device in reversed(list(devices.items())):
            try:
                device.close()
            except Exception as error:
                if not result or role + "-clean" in passed:
                    result = failure(role + " exit", error)
                else:
                    report(role + " cleanup", "unverified")
    report("overall", ("passed", "failed", "not run")[result])
    return result


def interrupt(sig, _):
    raise TimeoutError() if sig == signal.SIGALRM else InterruptedError()


if __name__ == "__main__":
    if len(sys.argv) != 5 or sys.argv[1] != "test":
        print("usage: accept.py test <vX.Y.Z[-pre]> <HEAD commit> <binary>  (independent Mac trial)",
              file=sys.stderr)
        sys.exit(0 if sys.argv[1:] == ["--help"] else 2)
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGALRM):
        signal.signal(sig, interrupt)
    signal.alarm(900)
    sys.exit(test(sys.argv[2], sys.argv[3], Path(sys.argv[4]).resolve()))
