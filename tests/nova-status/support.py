"""Shared test helpers: paths, fakes and a service harness."""
import json
import os
import shutil
import socket
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
LIB = REPO / "home/.local/lib/nova"
BIN = REPO / "home/.local/bin/nova-status"
sys.path.insert(0, str(LIB))
sys.path.insert(0, str(HERE))

import fixtures  # noqa: E402
from novastatus.service import Service  # noqa: E402
from novastatus.util import CommandResult  # noqa: E402


class TempCase(unittest.TestCase):
    """A temporary fixture root and a 0700 runtime directory per test."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="novastatus-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.root = self.tmp / "root"
        self.root.mkdir()
        self.xdg = self.tmp / "xdg"
        self.xdg.mkdir(mode=0o700)
        os.chmod(self.xdg, 0o700)
        self.run_dir = self.xdg / "nova" / "status"
        self.run_dir.mkdir(parents=True, mode=0o700)
        os.chmod(self.xdg / "nova", 0o700)

    def copy_fixture(self, name):
        shutil.copytree(HERE / "fixtures" / name, self.root, dirs_exist_ok=True)
        return self.root


class FakeRunner:
    """Scripted command runner recording every argument list."""

    def __init__(self, responses=None, stream=None):
        self.calls = []
        self.responses = responses if responses is not None else {}
        self.stream_obj = stream

    def run(self, argv, timeout=3.0):
        argv = list(argv)
        self.calls.append(argv)
        response = self.responses.get(tuple(argv))
        if callable(response):
            response = response()
        if response is None:
            raise FileNotFoundError(argv[0])
        return CommandResult(*response)

    def stream(self, argv):
        self.calls.append(list(argv))
        if self.stream_obj is None:
            raise FileNotFoundError(argv[0])
        return self.stream_obj


class FakeStream:
    """Event stream standing in for udevadm: write through .emit()."""

    def __init__(self):
        self.a, self.b = socket.socketpair()
        self.a.setblocking(False)
        self.closed = False

    def fileno(self):
        return self.a.fileno()

    def read(self):
        return self.a.recv(4096)

    def emit(self, data=b"UDEV event\n"):
        self.b.send(data)

    def close(self):
        if not self.closed:
            self.closed = True
            self.a.close()
            self.b.close()


class FakeClock:
    def __init__(self, start=1000.0):
        self.now = start

    def __call__(self):
        return self.now


def make_waiter(clock, limit=None):
    """Waiter that never sleeps: handles ready events, else jumps the clock."""
    def waiter(selector, timeout):
        events = selector.select(0)
        if events:
            return events
        if timeout is None:
            raise StopIteration("idle with no deadline")
        clock.now += timeout
        return []
    return waiter


class LiveService:
    """Runs a Service on a thread with the real clock."""

    def __init__(self, directory, sources, **kwargs):
        self.service = Service(directory, sources, **kwargs)
        self.thread = threading.Thread(target=self.service.serve_forever, daemon=True)

    def __enter__(self):
        self.thread.start()
        deadline = time.time() + 5
        while not (self.service.socket_path.exists() and self.service.state_path.exists()):
            if time.time() > deadline:
                raise RuntimeError("service did not start")
            time.sleep(0.01)
        return self.service

    def __exit__(self, *exc):
        self.service.request_stop()
        self.thread.join(5)


def read_state(directory):
    return json.loads((Path(directory) / "state.json").read_text())


def wait_for(predicate, timeout=3.0, step=0.01):
    deadline = time.time() + timeout
    while time.time() < deadline:
        value = predicate()
        if value:
            return value
        time.sleep(step)
    return predicate()


def ask(directory, line, timeout=3.0):
    """One request on a fresh connection; returns the reply line (bytes)."""
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.settimeout(timeout)
        sock.connect(str(Path(directory) / "control.sock"))
        sock.sendall(line)
        data = b""
        while not data.endswith(b"\n"):
            chunk = sock.recv(4096)
            if not chunk:
                break
            data += chunk
        return data
