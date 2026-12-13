"""AT-06, 08-11, 13-16: service core, lifecycle, CLI and unit file."""
import json
import os
import re
import shutil
import signal
import socket
import stat
import subprocess
import sys
import time
import unittest
from pathlib import Path
from unittest import mock

import fixtures as fx
from support import (BIN, HERE, LIB, REPO, FakeClock, FakeRunner, FakeStream, LiveService,
                     TempCase, ask, make_waiter, read_state, wait_for)
import novastatus.util as nutil
from novastatus.power import PowerSource
from novastatus.profile import ProfileSource
from novastatus.service import Service
from novastatus.source import Source
from novastatus.system import SystemSource
from test_sources import PPD


def standard_sources(root, runner=None, stream=None):
    runner = runner or FakeRunner(dict(PPD), stream=stream)
    return [PowerSource(root, runner), ProfileSource(root, runner), SystemSource(root)], runner


class TestSocket(TempCase):
    def test_at06_requests_and_replies(self):  # AT-06
        self.copy_fixture("laptop")
        sets = []
        runner = FakeRunner({
            ("powerprofilesctl", "get"): (0, "balanced\n"),
            ("powerprofilesctl", "list"): PPD[("powerprofilesctl", "list")],
            ("powerprofilesctl", "set", "performance"): lambda: (sets.append(1) or 0, ""),
        })
        sources, _ = standard_sources(self.root, runner)
        with LiveService(self.run_dir, sources):
            def reply(line):
                data = ask(self.run_dir, line)
                self.assertEqual(data.count(b"\n"), 1, data)
                return json.loads(data)
            self.assertEqual(reply(b'{"op":"set-profile","value":"performance"}\n'),
                             {"ok": True, "error": None})
            self.assertEqual(sets, [1])
            self.assertIn(["powerprofilesctl", "set", "performance"], runner.calls)
            self.assertEqual(reply(b'{"op":"refresh"}\n'), {"ok": True, "error": None})
            self.assertEqual(reply(b'{"op":"watch","source":"system"}\n'), {"ok": True, "error": None})
            for bad in (b'{"op":"reboot"}\n', b'{"op":"set-profile","value":"turbo"}\n',
                        b'{"op":"set-profile"}\n', b'{"op":"set-profile","value":["balanced"]}\n',
                        b'{"op":"watch","source":"power"}\n', b'{"op":5}\n', b'[1,2]\n',
                        b'not json\n', b'\xff\xfe\n', b'\n'):
                with self.subTest(bad=bad):
                    answer = reply(bad)
                    self.assertFalse(answer["ok"])
                    self.assertIsInstance(answer["error"], str)
            self.assertEqual(sets, [1])  # nothing else reached powerprofilesctl set
            big = b'{"op":"refresh","pad":"' + b"x" * 5000 + b'"}\n'
            self.assertFalse(reply(big)["ok"])
            self.assertTrue(reply(b'{"op":"refresh"}\n')["ok"])

    def test_at06_oversize_without_newline(self):  # AT-06
        sources, _ = standard_sources(self.root)
        with LiveService(self.run_dir, sources):
            with socket.socket(socket.AF_UNIX) as sock:
                sock.settimeout(3)
                sock.connect(str(self.run_dir / "control.sock"))
                sock.sendall(b"y" * 9000)  # no newline yet
                self.assertFalse(json.loads(sock.recv(4096))["ok"])
                sock.sendall(b"zzz\n" + b'{"op":"refresh"}\n')  # end of the long line, then a good one
                data = b""
                while data.count(b"\n") < 1:
                    data += sock.recv(4096)
                self.assertEqual(json.loads(data), {"ok": True, "error": None})

    def test_at06_watch_sends_nothing_more(self):  # AT-06
        sources, _ = standard_sources(self.root)
        with LiveService(self.run_dir, sources):
            with socket.socket(socket.AF_UNIX) as sock:
                sock.settimeout(0.5)
                sock.connect(str(self.run_dir / "control.sock"))
                sock.sendall(b'{"op":"watch","source":"system"}\n')
                self.assertEqual(json.loads(sock.recv(4096)), {"ok": True, "error": None})
                with self.assertRaises(TimeoutError):
                    sock.recv(4096)

    def test_at06_set_profile_refused_for_firmware_only(self):  # AT-06
        fx.add_platform_profile(self.root, "balanced")
        sources, runner = standard_sources(self.root, FakeRunner({}))
        with LiveService(self.run_dir, sources):
            answer = json.loads(ask(self.run_dir, b'{"op":"set-profile","value":"performance"}\n'))
            self.assertEqual(answer, {"ok": False, "error": "profile switching needs power-profiles-daemon"})

    def test_at06_commands_are_argument_lists_without_shell(self):  # AT-06
        runner = FakeRunner({("powerprofilesctl", "get"): (0, "balanced\n")})
        ProfileSource(self.root, runner).start(0.0)
        for call in runner.calls:
            self.assertIsInstance(call, list)
        popen_calls = []

        def fake_popen(argv, **kwargs):
            popen_calls.append((argv, kwargs))
            raise FileNotFoundError(argv[0])
        with mock.patch("subprocess.Popen", fake_popen):
            with self.assertRaises(FileNotFoundError):
                nutil.Runner().run(["powerprofilesctl", "set", "x; reboot"])
        argv, kwargs = popen_calls[0]
        self.assertEqual(argv, ["powerprofilesctl", "set", "x; reboot"])
        self.assertFalse(kwargs.get("shell"))
        for path in (LIB / "novastatus").glob("*.py"):
            self.assertNotRegex(path.read_text(), r"shell\s*=\s*True|os\.system|os\.popen|\beval\(|\bexec\(")


class CountingSource(Source):
    def __init__(self, name="counting", values=None, every=None):
        super().__init__()
        self.name = name
        self.values = values if values is not None else []
        self.every = every

    def interval(self, now):
        return self.every

    def _read(self):
        value = self.values[0] if len(self.values) == 1 else self.values.pop(0)
        if isinstance(value, Exception):
            raise value
        return {"value": value}


class TestChangeDetection(TempCase):
    def make(self, sources, clock=None, min_interval=0.1):
        clock = clock or FakeClock()
        service = Service(self.run_dir, sources, clock=clock, wall=lambda: clock.now,
                          waiter=make_waiter(clock), min_write_interval=min_interval,
                          log=lambda m: None)
        service.start()
        self.addCleanup(service.stop)
        return service, clock

    def test_at09_failing_at_start_and_others_continue(self):  # AT-09
        bad = CountingSource("bad", [RuntimeError("boom")])
        good = CountingSource("good", [1])
        self.make([bad, good])
        state = read_state(self.run_dir)["sources"]
        self.assertFalse(state["bad"]["available"])
        self.assertEqual(state["bad"]["error"], "boom")
        self.assertNotIn("value", state["bad"])
        self.assertEqual(state["good"], {"available": True, "error": None, "value": 1})

    def test_at09_failure_after_working_keeps_values(self):  # AT-09
        flaky = CountingSource("flaky", [7, OSError("gone"), 8], every=1.0)
        other = CountingSource("other", [1], every=1.0)
        service, clock = self.make([flaky, other], min_interval=0.0)
        self.assertEqual(read_state(self.run_dir)["sources"]["flaky"]["value"], 7)
        service.run_once()
        state = read_state(self.run_dir)["sources"]
        self.assertEqual(state["flaky"], {"available": True, "error": "gone", "value": 7})
        self.assertIsNone(state["other"]["error"])
        service.run_once()
        self.assertEqual(read_state(self.run_dir)["sources"]["flaky"],
                         {"available": True, "error": None, "value": 8})

    def test_at09_unchanged_values_do_not_rewrite(self):  # AT-09
        service, clock = self.make([CountingSource("steady", [1], every=1.0)])
        before = service.writes
        mtime = (self.run_dir / "state.json").stat().st_mtime_ns
        for _ in range(20):
            service.run_once()
        self.assertEqual(service.writes, before)
        self.assertEqual((self.run_dir / "state.json").stat().st_mtime_ns, mtime)

    def test_at09_rate_limit_holds(self):  # AT-09
        source = CountingSource("fast", list(range(1000)), every=0.01)
        service, clock = self.make([source], min_interval=0.1)
        start, writes_at_start = clock.now, service.writes
        while clock.now - start < 2.0:
            service.run_once()
        written = service.writes - writes_at_start
        self.assertGreater(written, 5)
        self.assertLessEqual(written, 21)  # at most 10 per second over 2 s (+1 edge)
        source.every = None
        clock.now += 0.2
        service.run_once()
        self.assertEqual(read_state(self.run_dir)["sources"]["fast"]["value"],
                         service._published["fast"]["value"])

    def test_at11_state_file_is_atomic_and_private(self):  # AT-11
        self.make([CountingSource("a", [1])])
        self.assertEqual(stat.S_IMODE((self.run_dir / "state.json").stat().st_mode), 0o600)
        self.assertEqual([p for p in self.run_dir.iterdir() if p.name.endswith(".tmp")], [])
        document = read_state(self.run_dir)
        self.assertEqual(document["schema"], 1)
        self.assertIsInstance(document["updated"], float)

    def test_at08_watch_refreshes_every_3s_then_stops_after_10s(self):  # AT-08
        self.copy_fixture("laptop")
        clock = FakeClock()
        system = SystemSource(self.root)
        service = Service(self.run_dir, [system], clock=clock, wall=lambda: clock.now,
                          waiter=make_waiter(clock), min_write_interval=0.0, log=lambda m: None)
        service.start()
        self.addCleanup(service.stop)
        reads = []
        original = system._read
        system._read = lambda: (reads.append(clock.now), original())[1]
        client = socket.socket(socket.AF_UNIX)
        self.addCleanup(client.close)
        client.connect(str(self.run_dir / "control.sock"))
        client.sendall(b'{"op":"watch","source":"system"}\n')
        service.run_once()  # accepts the connection
        service.run_once()  # reads the request
        self.assertEqual(json.loads(client.recv(4096)), {"ok": True, "error": None})
        watch_start = clock.now
        reads.clear()
        while clock.now - watch_start < 30:
            service.run_once()
        gaps = [b - a for a, b in zip(reads, reads[1:])]
        self.assertGreaterEqual(len(reads), 9)
        self.assertLessEqual(max(gaps), 3.0 + 1e-6)
        client.close()
        service.run_once()  # the service notices the disconnect
        left = clock.now
        reads.clear()
        while service._timeout(clock.now) is not None and clock.now - left < 60:
            service.run_once()
        self.assertTrue(all(t - left <= 10.0 + 3.0 for t in reads), reads)
        self.assertIsNone(system.next_due)
        later = len(reads)
        clock.now += 100
        self.assertIsNone(service._timeout(clock.now))
        self.assertEqual(len(reads), later)

    def test_at08_no_sampling_without_watchers_after_start(self):  # AT-08
        self.copy_fixture("laptop")
        system = SystemSource(self.root)
        service, clock = self.make([system])
        self.assertIsNone(system.next_due)
        self.assertIsNone(service._timeout(clock.now))

    def test_at13_idle_wakeups_in_60s(self):  # AT-13
        self.copy_fixture("laptop")
        stream = FakeStream()
        self.addCleanup(stream.close)
        sources, _ = standard_sources(self.root, stream=stream)
        service, clock = self.make(sources)
        begin, base = clock.now, service.iterations
        while clock.now - begin < 60:
            service.run_once()
        wakeups = service.iterations - base
        self.assertLess(wakeups, 5, wakeups)


class TestPowerEvents(TempCase):
    def test_at16_event_published_within_1s(self):  # AT-16
        self.copy_fixture("laptop")
        stream = FakeStream()
        sources, _ = standard_sources(self.root, stream=stream)
        with LiveService(self.run_dir, sources):
            self.assertIs(read_state(self.run_dir)["sources"]["power"]["onAc"], False)
            fx.add_ac(self.root, 1)
            fx.add_battery(self.root, status="Charging", capacity=51,
                           energy=(30600000, 60000000), power=15000000)
            began = time.monotonic()
            stream.emit()
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["power"]["onAc"] is True, 1.0))
            self.assertLess(time.monotonic() - began, 1.0)
            self.assertEqual(read_state(self.run_dir)["sources"]["power"]["batteries"][0]["state"], "charging")

    def test_at16_without_udevadm_uses_5s_reread(self):  # AT-16
        runner = FakeRunner({})  # stream() raises FileNotFoundError, like a missing udevadm
        source = PowerSource(self.root, runner)
        source.start(100.0)
        self.assertEqual(source.next_due, 105.0)
        self.assertEqual(source.event_streams(), [])
        stream = FakeStream()
        self.addCleanup(stream.close)
        with_stream = PowerSource(self.root, FakeRunner({}, stream=stream))
        with_stream.start(100.0)
        self.assertEqual(with_stream.next_due, 160.0)
        self.assertEqual(runner.calls[0][:2], ["udevadm", "monitor"])
        self.assertIn("--subsystem-match=power_supply", runner.calls[0])

    def test_at16_stream_end_falls_back_to_polling(self):  # AT-16
        stream = FakeStream()
        self.addCleanup(stream.close)
        source = PowerSource(self.root, FakeRunner({}, stream=stream))
        source.start(0.0)
        stream.b.close()  # monitor ended
        source.on_event(stream, 10.0)
        self.assertEqual(source.next_due, 15.0)
        self.assertEqual(source.event_streams(), [])


class TestSecurity(TempCase):
    def test_at11_modes(self):  # AT-11
        sources, _ = standard_sources(self.root)
        with LiveService(self.run_dir, sources):
            self.assertEqual(stat.S_IMODE((self.run_dir / "control.sock").stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE((self.run_dir / "state.json").stat().st_mode), 0o600)

    def test_at11_peer_uid_mismatch_rejected(self):  # AT-11
        sources, _ = standard_sources(self.root)
        with LiveService(self.run_dir, sources, peer_uid_fn=lambda s: os.getuid() + 1):
            with socket.socket(socket.AF_UNIX) as sock:
                sock.settimeout(2)
                sock.connect(str(self.run_dir / "control.sock"))
                try:
                    sock.sendall(b'{"op":"refresh"}\n')
                    data = sock.recv(100)
                except OSError:
                    data = b""
                self.assertEqual(data, b"")  # closed without a reply

    def test_at11_real_peer_credentials_accepted(self):  # AT-11
        sources, _ = standard_sources(self.root)
        with LiveService(self.run_dir, sources):
            self.assertTrue(json.loads(ask(self.run_dir, b'{"op":"refresh"}\n'))["ok"])


class TestNoExecAndRoot(TempCase):
    def test_at14_no_exec_starts_nothing(self):  # AT-14
        self.copy_fixture("laptop")
        runner = nutil.Runner(no_exec=True)
        sources = [PowerSource(self.root, runner), ProfileSource(self.root, runner), SystemSource(self.root)]
        with mock.patch("subprocess.Popen") as popen:
            with LiveService(self.run_dir, sources):
                ask(self.run_dir, b'{"op":"set-profile","value":"performance"}\n')
                ask(self.run_dir, b'{"op":"refresh"}\n')
            popen.assert_not_called()
        self.assertEqual(sources[0].event_streams(), [])
        self.assertEqual(sources[1].snapshot()["active"], "balanced")  # platform profile instead

    def test_at14_env_helpers(self):  # AT-14
        self.assertEqual(nutil.root_from_env({"NOVA_STATUS_ROOT": "/x"}), Path("/x"))
        self.assertEqual(nutil.root_from_env({}), Path("/"))
        self.assertTrue(nutil.no_exec_from_env({"NOVA_STATUS_NO_EXEC": "1"}))
        self.assertFalse(nutil.no_exec_from_env({"NOVA_STATUS_NO_EXEC": "0"}))
        with self.assertRaises(nutil.ExecDisabled):
            nutil.Runner(no_exec=True).run(["true"])
        with self.assertRaises(nutil.ExecDisabled):
            nutil.Runner(no_exec=True).stream(["true"])

    def test_at14_every_path_goes_through_the_root(self):  # AT-14
        for path in (LIB / "novastatus").glob("*.py"):
            for number, line in enumerate(path.read_text().splitlines(), 1):
                if line.lstrip().startswith("#"):
                    continue
                for match in re.finditer(r"""["'](/(?:sys|proc)[^"']*)["']""", line):
                    self.fail(f"{path.name}:{number} hard-codes {match.group(1)}")
        fx.add_battery(self.root, capacity=13)
        fx.set_proc(self.root, total_kib=2048 * 1024, avail_kib=1024 * 1024)
        power, system = PowerSource(self.root), SystemSource(self.root)
        power.start(0.0)
        system.add_watcher(0.0)
        self.assertEqual(power.snapshot()["batteries"][0]["percent"], 13)
        self.assertEqual(system.snapshot()["memoryTotalMiB"], 2048)


def cli_env(test, **extra):
    env = {"PATH": os.environ.get("PATH", "/usr/bin"), "XDG_RUNTIME_DIR": str(test.xdg),
           "PYTHONPATH": str(HERE / "standin"), "HOME": str(test.tmp / "home"),
           "NOVA_STATUS_ROOT": str(test.root), "NOVA_STATUS_NO_EXEC": "1"}
    env.update(extra)
    return env


def start_process(test, **extra):
    proc = subprocess.Popen([sys.executable, str(BIN), "run"], env=cli_env(test, **extra),
                            cwd=str(test.tmp), stderr=subprocess.PIPE, stdout=subprocess.PIPE)

    def cleanup():
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        proc.stderr.close()
        proc.stdout.close()
    test.addCleanup(cleanup)
    return proc


def wait_ready(test, proc):
    wait_for(lambda: ((test.run_dir / "control.sock").exists() and (test.run_dir / "state.json").exists())
             or proc.poll() is not None, 5)
    test.assertIsNone(proc.poll())


def run_cli(test, *args, **extra):
    return subprocess.run([sys.executable, str(BIN), *args], env=cli_env(test, **extra),
                          cwd=str(test.tmp), capture_output=True, text=True, timeout=15)


class TestLifecycle(TempCase):
    def setUp(self):
        super().setUp()
        self.copy_fixture("laptop")

    def test_at10_second_instance_exits_zero(self):  # AT-10
        first = start_process(self)
        wait_ready(self, first)
        second = run_cli(self, "run")
        self.assertEqual(second.returncode, 0)
        self.assertIn("already running", second.stderr)
        self.assertIsNone(first.poll())
        self.assertTrue(json.loads(ask(self.run_dir, b'{"op":"refresh"}\n'))["ok"])

    def test_at10_stale_socket_replaced(self):  # AT-10
        stale = socket.socket(socket.AF_UNIX)
        stale.bind(str(self.run_dir / "control.sock"))
        stale.close()  # the socket file stays, nobody listens
        self.assertTrue((self.run_dir / "control.sock").exists())
        proc = start_process(self)
        wait_ready(self, proc)
        self.assertTrue(json.loads(ask(self.run_dir, b'{"op":"refresh"}\n'))["ok"])

    def test_at10_sigterm_removes_socket_keeps_state(self):  # AT-10
        proc = start_process(self)
        wait_ready(self, proc)
        proc.send_signal(signal.SIGTERM)
        self.assertEqual(proc.wait(5), 0)
        self.assertFalse((self.run_dir / "control.sock").exists())
        self.assertEqual(read_state(self.run_dir)["schema"], 1)

    def test_at10_unusable_runtime_folder_exits_one(self):  # AT-10
        os.chmod(self.xdg, 0o755)
        result = run_cli(self, "run")
        self.assertEqual(result.returncode, 1)
        self.assertTrue(result.stderr.strip())
        result = run_cli(self, "run", XDG_RUNTIME_DIR="")
        self.assertEqual(result.returncode, 1)
        self.assertTrue(result.stderr.strip())

    def test_at15_cli_get_and_set_profile(self):  # AT-15
        proc = start_process(self)
        wait_ready(self, proc)
        everything = json.loads(run_cli(self, "get").stdout)
        self.assertEqual(set(everything["sources"]),  # CR-009 adds four sources, CR-110 health
                         {"power", "profile", "system", "network", "bluetooth", "keyboard", "audio", "health"})
        power = run_cli(self, "get", "power")
        self.assertEqual(power.returncode, 0)
        self.assertEqual(json.loads(power.stdout)["batteries"][0]["id"], "BAT0")
        self.assertEqual(run_cli(self, "get", "nope").returncode, 1)
        refused = run_cli(self, "set-profile", "performance")
        self.assertEqual(refused.returncode, 1)
        self.assertIn("power-profiles-daemon", refused.stderr)
        self.assertEqual(run_cli(self, "set-profile").returncode, 2)
        self.assertEqual(run_cli(self).returncode, 2)

    def test_at15_cli_without_service(self):  # AT-15
        self.assertEqual(run_cli(self, "get").returncode, 1)
        self.assertEqual(run_cli(self, "set-profile", "balanced").returncode, 1)

    def test_at15_unit_file(self):  # AT-15
        text = (REPO / "home/.config/systemd/user/nova-status.service").read_text()
        for line in ("Restart=on-failure", "NoNewPrivileges=yes", "PrivateTmp=yes",
                     "ProtectSystem=strict", "ReadWritePaths=%t/nova"):
            self.assertIn(line, text.splitlines())
        for section in ("[Unit]", "[Service]", "[Install]"):
            self.assertIn(section, text)
        self.assertRegex(text, r"(?m)^ExecStart=%h/\.local/bin/nova-status run$")
        if shutil.which("systemd-analyze"):
            home = self.tmp / "home"
            (home / ".local/bin").mkdir(parents=True)
            target = home / ".local/bin/nova-status"
            target.write_text("#!/bin/sh\n")
            target.chmod(0o755)
            unit = self.tmp / "nova-status.service"
            unit.write_text(text)
            result = subprocess.run(["systemd-analyze", "--user", "verify", str(unit)],
                                    env={"PATH": os.environ["PATH"], "HOME": str(home),
                                         "XDG_RUNTIME_DIR": str(self.xdg)},
                                    capture_output=True, text=True, timeout=30)
            bad = [l for l in result.stderr.splitlines()
                   if "Unknown key" in l or "Unknown section" in l or "Invalid" in l]
            self.assertEqual(bad, [], result.stderr)

    def test_executable_has_shebang_and_mode(self):
        self.assertTrue(os.access(BIN, os.X_OK))
        self.assertEqual(BIN.read_text().splitlines()[0], "#!/usr/bin/env python3")


if __name__ == "__main__":
    unittest.main()
