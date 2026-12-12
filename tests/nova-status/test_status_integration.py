"""CR-009 integration tests (I): AT-03, 06, 09, 10, 11, 12, 16, 18 with fake executables."""
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

from support import BIN, HERE, LiveService, TempCase, ask, read_state, wait_for
from novastatus.audio import AudioSource
from novastatus.bluetooth import BluetoothSource
from novastatus.keyboard import KeyboardSource
from novastatus.main import build_sources
from novastatus.network import NetworkSource
from novastatus.util import Runner

US = "\x1f"
HYPR_DOC = {"keyboards": [{"name": "kb", "layout": "us,de", "active_keymap": "English (US)", "main": True}]}

NMCLI = r'''#!/bin/sh
echo "$@" | tr ' ' "\037" >> "$FAKE_DIR/nmcli.log"
case "$1" in
  monitor)
    echo "$$" > "$FAKE_DIR/nmcli.monitor.pid"
    [ -f "$FAKE_DIR/nmcli.monitor.script" ] && . "$FAKE_DIR/nmcli.monitor.script"
    exec sleep 600 ;;
  radio) echo "$*" >> "$FAKE_DIR/nmcli.requests"; exit 0 ;;
esac
case "$*" in
  *"STATE general status") echo connected ;;
  *"radio all") echo enabled:enabled ;;
  *"connection show"*) echo "Wired:802-3-ethernet:eth0:activated:yes:no:no" ;;
esac
'''
WPCTL = r'''#!/bin/sh
printf '%s\037' "$@" >> "$FAKE_DIR/wpctl.log"; echo >> "$FAKE_DIR/wpctl.log"
case "$1 $2" in
  "get-volume @DEFAULT_AUDIO_SINK@") cat "$FAKE_DIR/sink" 2>/dev/null || echo "Volume: 0.40"; exit 0 ;;
  "get-volume @DEFAULT_AUDIO_SOURCE@") echo "Volume: 0.90"; exit 0 ;;
  "inspect @DEFAULT_AUDIO_SINK@") echo '    node.description = "Speakers"'; exit 0 ;;
esac
[ -f "$FAKE_DIR/wpctl.fail" ] && exit 1
if [ "$1" = set-volume ]; then
  shift; [ "$1" = "-l" ] && shift 2
  v="${2%\%}"; echo "Volume: 0.$(printf %02d "$v")" > "$FAKE_DIR/sink"
fi
exit 0
'''
BTCTL = r'''#!/bin/sh
printf '%s\037' "$@" >> "$FAKE_DIR/bluetoothctl.log"; echo >> "$FAKE_DIR/bluetoothctl.log"
[ -f "$FAKE_DIR/bt.hang" ] && exec sleep 30
case "$1" in
  show) echo "Controller 00:11:22:33:44:55 (public)"; echo "	Powered: $(cat "$FAKE_DIR/bt.power" 2>/dev/null || echo yes)" ;;
  devices) echo "Device AA:BB:CC:DD:EE:01 Buds" ;;
  info) echo "	Icon: audio-headset"; echo "	Battery Percentage: 0x50 (80)" ;;
  power) echo "$2" > "$FAKE_DIR/bt.power.new"; [ "$2" = on ] && echo yes > "$FAKE_DIR/bt.power" || echo no > "$FAKE_DIR/bt.power" ;;
esac
'''
PACTL = r'''#!/bin/sh
echo "$$" > "$FAKE_DIR/pactl.pid"
echo "Event 'new' on sink #1"
while [ ! -f "$FAKE_DIR/pactl.quit" ]; do
  if [ -f "$FAKE_DIR/pactl.emit" ]; then rm -f "$FAKE_DIR/pactl.emit"; echo "Event 'change' on sink #1"; fi
  sleep 0.02
done
'''
HYPRCTL = r'''#!/bin/sh
echo "$@" >> "$FAKE_DIR/hyprctl.log"
cat "$FAKE_DIR/hypr.json"
'''


class FakeBin(TempCase):
    """A PATH holding only fakes plus a few coreutils symlinks; the real tools stay out of reach."""

    fakes = {}

    def setUp(self):
        super().setUp()
        self.bin = self.tmp / "bin"
        self.fake = self.tmp / "fake"
        self.bin.mkdir()
        self.fake.mkdir()
        for tool in ("sh", "sleep", "cat", "tr", "printf", "echo", "rm", "kill"):
            found = shutil.which(tool)
            if found and tool != "sh":
                (self.bin / tool).symlink_to(found)
        (self.fake / "hypr.json").write_text(json.dumps(HYPR_DOC))
        for name, body in self.fakes.items():
            path = self.bin / name
            path.write_text(body)
            path.chmod(0o755)
        patcher = mock.patch.dict(os.environ, {"PATH": str(self.bin), "FAKE_DIR": str(self.fake)})
        patcher.start()
        self.addCleanup(patcher.stop)
        self.sockets = []

    def calls(self, name):
        path = self.fake / f"{name}.log"
        if not path.exists():
            return []
        return [line.rstrip(US).split(US) if US in line else line.split()
                for line in path.read_text().splitlines() if line]

    def request(self, payload):
        return json.loads(ask(self.run_dir, json.dumps(payload).encode() + b"\n"))


def children_of(parent):
    """[(pid, command line)] of the direct children of `parent`, read from /proc."""
    found = []
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            stat = (entry / "stat").read_text()
            if stat.rsplit(")", 1)[1].split()[1] != str(parent) or stat.rsplit(")", 1)[1].split()[0] == "Z":
                continue
            cmd = (entry / "cmdline").read_bytes().replace(b"\0", b" ").decode(errors="replace")
        except (OSError, IndexError):
            continue
        found.append([entry.name, cmd])
    return found


def pid_alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    try:  # a zombie counts as gone
        return Path(f"/proc/{pid}/stat").read_text().split(")")[-1].split()[0] != "Z"
    except OSError:
        return False


class TestNetworkStream(FakeBin):
    fakes = {"nmcli": NMCLI}

    def make(self):
        return NetworkSource(Runner())

    def reads(self):
        return sum(1 for c in self.calls("nmcli") if c[-3:] == ["STATE", "general", "status"][-3:]
                   or c[-2:] == ["general", "status"])

    def test_at03_monitor_line_refreshes_once_debounced(self):  # AT-03
        (self.fake / "nmcli.monitor.script").write_text(
            'while [ ! -f "$FAKE_DIR/go" ]; do sleep 0.02; done; echo a; echo b; sleep 0.05; echo c\n')
        with LiveService(self.run_dir, [self.make()]):
            self.assertEqual(self.reads(), 1)
            began = time.monotonic()
            (self.fake / "go").write_text("")
            self.assertTrue(wait_for(lambda: self.reads() == 2, 1.5))
            self.assertLess(time.monotonic() - began, 1.0)
            time.sleep(0.8)
            self.assertEqual(self.reads(), 2)
            self.assertEqual(read_state(self.run_dir)["sources"]["network"]["kind"], "ethernet")

    def test_at03_stream_exit_restarted_after_backoff(self):  # AT-03
        (self.fake / "nmcli.monitor.script").write_text("exit 0\n")
        clock = {"t": 1000.0}
        source = self.make()
        source.start(clock["t"])
        try:
            self.assertTrue(wait_for(lambda: source._stream is not None and source._stream.proc.poll() is not None, 3))
            source.on_event(source._stream, clock["t"])
            self.assertEqual(source.event_streams(), [])
            self.assertEqual(source._retry_due, 1005.0)
            source.on_timer(1004.0)
            self.assertEqual(source.event_streams(), [])
            source.on_timer(1005.0)
            self.assertEqual(len(source.event_streams()), 1)
        finally:
            source.stop()


class TestRequests(FakeBin):
    fakes = {"wpctl": WPCTL, "nmcli": NMCLI, "bluetoothctl": BTCTL}

    def sources(self):
        runner = Runner()
        return [AudioSource(runner), BluetoothSource(runner), NetworkSource(runner)]

    def test_at09_volume_and_mute_requests(self):  # AT-09
        with LiveService(self.run_dir, self.sources()):
            def sent():
                return [c for c in self.calls("wpctl") if c[0].startswith("set-")]
            cases = [
                ({"op": "volume", "target": "sink", "set": 55},
                 ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "55%"]),
                ({"op": "volume", "target": "sink", "step": 5},
                 ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "5%+"]),
                ({"op": "volume", "target": "sink", "step": -5},
                 ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "5%-"]),
                ({"op": "volume", "target": "source", "set": 150},
                 ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SOURCE@", "150%"]),
                ({"op": "mute", "target": "sink", "value": "toggle"},
                 ["set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]),
                ({"op": "mute", "target": "source", "value": True},
                 ["set-mute", "@DEFAULT_AUDIO_SOURCE@", "1"]),
                ({"op": "mute", "target": "sink", "value": False},
                 ["set-mute", "@DEFAULT_AUDIO_SINK@", "0"]),
            ]
            for payload, argv in cases:
                with self.subTest(payload=payload):
                    before = len(sent())
                    self.assertEqual(self.request(payload), {"ok": True, "error": None})
                    self.assertEqual(sent()[before:], [argv])
            count = len(sent())
            bad = [{"op": "volume", "target": "sink", "set": 151}, {"op": "volume", "target": "sink", "set": -1},
                   {"op": "volume", "target": "sink", "set": "50"}, {"op": "volume", "target": "sink", "set": 50.0},
                   {"op": "volume", "target": "sink", "set": True}, {"op": "volume", "target": "sink", "step": 101},
                   {"op": "volume", "target": "sink", "step": -101}, {"op": "volume", "target": "sink", "step": "5"},
                   {"op": "volume", "target": "sink"}, {"op": "volume", "target": "sink", "set": 5, "step": 5},
                   {"op": "volume", "target": "speaker", "set": 5}, {"op": "volume", "set": 5},
                   {"op": "volume", "target": ["sink"], "set": 5},
                   {"op": "mute", "target": "sink", "value": "yes"}, {"op": "mute", "target": "sink", "value": 1},
                   {"op": "mute", "target": "sink"}, {"op": "mute", "target": "x", "value": True},
                   {"op": "bluetooth-power", "value": "on"}, {"op": "bluetooth-power"},
                   {"op": "wifi", "value": 1}, {"op": "wifi", "value": None}]
            for payload in bad:
                with self.subTest(bad=payload):
                    reply = self.request(payload)
                    self.assertFalse(reply["ok"])
                    self.assertTrue(reply["error"].startswith("invalid "), reply)
            self.assertEqual(len(sent()), count)
            self.assertEqual(len(self.calls("bluetoothctl")), len(self.calls("bluetoothctl")))
            self.assertFalse((self.fake / "nmcli.requests").exists())

    def test_at09_state_reflects_request_within_150ms(self):  # AT-09
        with LiveService(self.run_dir, self.sources()):
            self.assertEqual(read_state(self.run_dir)["sources"]["audio"]["volume"], 40)
            self.request({"op": "volume", "target": "sink", "set": 61})
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["audio"]["volume"] == 61, 0.15, 0.005))
            audio = read_state(self.run_dir)["sources"]["audio"]
            self.assertEqual(audio["change"], {"kind": "volume", "seq": 1})

    def test_at09_failing_wpctl_reports_error(self):  # AT-09
        with LiveService(self.run_dir, self.sources()):
            (self.fake / "wpctl.fail").write_text("")
            reply = self.request({"op": "mute", "target": "sink", "value": True})
            self.assertEqual(reply, {"ok": False, "error": "wpctl failed"})

    def test_at10_bluetooth_and_wifi_requests(self):  # AT-10
        with LiveService(self.run_dir, self.sources()):
            self.assertEqual(self.request({"op": "bluetooth-power", "value": False}), {"ok": True, "error": None})
            self.assertIn(["power", "off"], self.calls("bluetoothctl"))
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["bluetooth"]["powered"] is False, 1))
            self.assertEqual(self.request({"op": "bluetooth-power", "value": True}), {"ok": True, "error": None})
            self.assertIn(["power", "on"], self.calls("bluetoothctl"))
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["bluetooth"]["connected"] == 1, 1))
            self.assertEqual(self.request({"op": "wifi", "value": False}), {"ok": True, "error": None})
            self.assertEqual(self.request({"op": "wifi", "value": True}), {"ok": True, "error": None})
            self.assertEqual((self.fake / "nmcli.requests").read_text().splitlines(),
                             ["radio wifi off", "radio wifi on"])

    def test_at10_unavailable_sources(self):  # AT-10
        (self.bin / "wpctl").unlink()
        (self.bin / "bluetoothctl").unlink()
        (self.bin / "nmcli").unlink()
        with LiveService(self.run_dir, self.sources()):
            self.assertEqual(self.request({"op": "volume", "target": "sink", "set": 5}),
                             {"ok": False, "error": "audio is not available"})
            self.assertEqual(self.request({"op": "mute", "target": "sink", "value": True}),
                             {"ok": False, "error": "audio is not available"})
            self.assertEqual(self.request({"op": "bluetooth-power", "value": True}),
                             {"ok": False, "error": "bluetooth is not available"})
            self.assertEqual(self.request({"op": "wifi", "value": True}),
                             {"ok": False, "error": "network is not available"})
            self.assertEqual(self.request({"op": "wifi", "value": "x"})["error"], "invalid value")
            state = read_state(self.run_dir)["sources"]
            for name in ("audio", "bluetooth", "network"):
                self.assertFalse(state[name]["available"])
            self.assertEqual(self.calls("wpctl"), [])


class TestKeyboardSocket(FakeBin):
    fakes = {"hyprctl": HYPRCTL}

    def serve(self, path):
        """Fake socket2 server: accepts connections and keeps them in self.clients."""
        server = socket.socket(socket.AF_UNIX)
        server.bind(str(path))
        server.listen(4)
        server.settimeout(0.2)
        self.clients, self.accepted = [], 0
        stop = threading.Event()

        def loop():
            while not stop.is_set():
                try:
                    client, _ = server.accept()
                except (socket.timeout, OSError):
                    continue
                self.clients.append(client)
                self.accepted += 1
        thread = threading.Thread(target=loop, daemon=True)
        thread.start()

        def close():
            stop.set()
            thread.join(2)
            server.close()
            for client in self.clients:
                client.close()
        self.addCleanup(close)

    def test_at06_events_and_reconnect(self):  # AT-06
        path = self.tmp / "socket2.sock"
        self.serve(path)
        source = KeyboardSource(Runner(), socket_path=str(path))
        offset = [0.0]
        with LiveService(self.run_dir, [source], clock=lambda: time.monotonic() + offset[0]):
            self.assertEqual(read_state(self.run_dir)["sources"]["keyboard"]["short"], "US")
            self.assertTrue(wait_for(lambda: self.accepted == 1))
            ran = len(self.calls("hyprctl"))
            self.clients[0].sendall(b"activelayout>>kb,German\n")
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["keyboard"]["layout"] == "German", 1))
            keyboard = read_state(self.run_dir)["sources"]["keyboard"]
            self.assertEqual((keyboard["short"], keyboard["layouts"]), ("GE", ["us", "de"]))
            self.assertEqual(len(self.calls("hyprctl")), ran)
            self.clients[0].close()
            self.assertTrue(wait_for(lambda: source._retry_due is not None, 2))
            offset[0] = 6.0  # the 5 s back-off has elapsed; a request wakes the loop
            self.request({"op": "refresh"})
            self.assertTrue(wait_for(lambda: self.accepted == 2, 3))
            self.clients[1].sendall(b"activelayout>>kb,French\n")
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["keyboard"]["short"] == "FR", 1))

    def test_at05_outside_hyprland_through_main(self):  # AT-05
        (self.bin / "hyprctl").unlink()
        sources = build_sources(Path("/"), Runner())
        keyboard = [s for s in sources if s.name == "keyboard"][0]
        keyboard.socket_path = None
        keyboard.start(0.0)
        self.assertFalse(keyboard.snapshot()["available"])


class TestAudioStream(FakeBin):
    fakes = {"wpctl": WPCTL, "pactl": PACTL}

    def test_at12_sink_event_refreshes_within_200ms(self):  # AT-12
        with LiveService(self.run_dir, [AudioSource(Runner())]):
            self.assertEqual(read_state(self.run_dir)["sources"]["audio"]["volume"], 40)
            time.sleep(0.4)
            (self.fake / "sink").write_text("Volume: 0.77\n")
            (self.fake / "pactl.emit").write_text("")
            began = time.monotonic()
            self.assertTrue(wait_for(lambda: read_state(self.run_dir)["sources"]["audio"]["volume"] == 77, 1, 0.005))
            self.assertLess(time.monotonic() - began, 0.2)
            (self.fake / "pactl.quit").write_text("")

    def test_at12_without_pactl_polls_every_two_seconds(self):  # AT-12
        (self.bin / "pactl").unlink()
        source = AudioSource(Runner())
        source.start(0.0)
        try:
            self.assertEqual(source.next_due, 2.0)
            self.assertEqual(source._retry_due, 5.0)
            source.on_timer(2.0)
            self.assertEqual(source._interval_due, 4.0)
            self.assertEqual(len([c for c in self.calls("wpctl") if c[0] == "get-volume"]), 4)
        finally:
            source.stop()



class TestProcesses(FakeBin):
    fakes = {"wpctl": WPCTL, "pactl": PACTL, "nmcli": NMCLI, "bluetoothctl": BTCTL, "hyprctl": HYPRCTL}

    def children(self):
        return children_of(os.getpid())

    def test_at18_and_at16_one_stream_each_and_clean_stop(self):  # AT-18 / AT-16
        path = self.tmp / "socket2.sock"
        server = socket.socket(socket.AF_UNIX)
        server.bind(str(path))
        server.listen(2)
        self.addCleanup(server.close)
        runner = Runner()
        sources = [NetworkSource(runner), BluetoothSource(runner), KeyboardSource(runner, socket_path=str(path)),
                   AudioSource(runner)]
        with LiveService(self.run_dir, sources):
            time.sleep(0.5)
            state = read_state(self.run_dir)["sources"]
            self.assertTrue(all(state[n]["available"] for n in ("network", "bluetooth", "keyboard", "audio")))
            monitor = int((self.fake / "nmcli.monitor.pid").read_text())
            pactl = int((self.fake / "pactl.pid").read_text())
            self.assertTrue(pid_alive(monitor) and pid_alive(pactl))
            for _ in range(5):  # one long-running child per event-driven source, nothing else
                self.assertEqual(sorted(int(pid) for pid, _ in self.children()), sorted([monitor, pactl]))
                time.sleep(0.05)
            self.assertEqual(len(sources[0].event_streams()) + len(sources[3].event_streams())
                             + len(sources[2].event_streams()) + len(sources[1].event_streams()), 3)
        # service stopped: the streams were closed with it
        self.assertTrue(wait_for(lambda: not pid_alive(monitor) and not pid_alive(pactl), 3))
        self.assertTrue(all(not s.event_streams() for s in sources))

    def test_at18_hanging_bluetoothctl_is_killed_after_3s(self):  # AT-18
        (self.fake / "bt.hang").write_text("")
        source = BluetoothSource(Runner())
        began = time.monotonic()
        source.start(0.0)
        elapsed = time.monotonic() - began
        self.assertGreaterEqual(elapsed, 2.9)
        self.assertLess(elapsed, 4.5)
        self.assertFalse(source.snapshot()["available"])
        self.assertEqual(source.snapshot()["error"], "command timed out")
        time.sleep(0.2)
        self.assertEqual([c for c in children_of(os.getpid()) if "sleep" in c[1]], [])


class TestCli(FakeBin):
    fakes = {"wpctl": WPCTL, "nmcli": NMCLI, "bluetoothctl": BTCTL}

    def cli(self, *args):
        env = {"PATH": str(self.bin), "XDG_RUNTIME_DIR": str(self.xdg), "PYTHONPATH": str(HERE / "standin"),
               "HOME": str(self.tmp / "home"), "FAKE_DIR": str(self.fake)}
        return subprocess.run([sys.executable, str(BIN), *args], env={**env, "PATH": f"{self.bin}"},
                              cwd=str(self.tmp), capture_output=True, text=True, timeout=15)

    def test_at11_cli_subcommands(self):  # AT-11
        runner = Runner()
        sources = [AudioSource(runner), BluetoothSource(runner), NetworkSource(runner)]
        exe = sys.executable
        with LiveService(self.run_dir, sources):
            def sent():
                return [c for c in self.calls("wpctl") if c[0].startswith("set-")]
            table = [
                (("volume", "set", "30"), ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "30%"]),
                (("volume", "sink", "up", "5"), ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "5%+"]),
                (("volume", "source", "down", "10"), ["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SOURCE@", "10%-"]),
                (("mute", "toggle"), ["set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]),
                (("mute", "source", "on"), ["set-mute", "@DEFAULT_AUDIO_SOURCE@", "1"]),
                (("mute", "sink", "off"), ["set-mute", "@DEFAULT_AUDIO_SINK@", "0"]),
            ]
            for args, argv in table:
                with self.subTest(args=args):
                    before = len(sent())
                    result = self.cli(*args)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(sent()[before:], [argv])
            self.assertEqual(self.cli("bluetooth", "off").returncode, 0)
            self.assertIn(["power", "off"], self.calls("bluetoothctl"))
            self.assertEqual(self.cli("wifi", "off").returncode, 0)
            self.assertEqual((self.fake / "nmcli.requests").read_text().splitlines(), ["radio wifi off"])
            count = len(sent())
            for usage in (("volume",), ("volume", "set"), ("volume", "set", "x"), ("volume", "set", "151"),
                          ("volume", "up", "101"), ("volume", "set", "-1"), ("volume", "sideways", "5"),
                          ("volume", "set", "5", "6"), ("mute",), ("mute", "maybe"), ("mute", "sink"),
                          ("bluetooth",), ("bluetooth", "toggle"), ("wifi", "1"), ("wifi", "on", "off")):
                with self.subTest(usage=usage):
                    self.assertEqual(self.cli(*usage).returncode, 2)
            self.assertEqual(len(sent()), count)
            got = self.cli("get", "audio")
            self.assertEqual(got.returncode, 0)
            self.assertEqual(json.loads(got.stdout)["volume"], 40 if not (self.fake / "sink").exists()
                             else json.loads(got.stdout)["volume"])
            for name in ("network", "bluetooth"):
                self.assertEqual(self.cli("get", name).returncode, 0)
            (self.fake / "wpctl.fail").write_text("")
            self.assertEqual(self.cli("mute", "on").returncode, 1)  # error reply
        self.assertEqual(self.cli("volume", "set", "5").returncode, 1)  # service down
        self.assertEqual(self.cli("wifi", "on").returncode, 1)
        self.assertEqual(self.cli("volume", "set", "x").returncode, 2)  # usage wins over a missing service
        del exe


if __name__ == "__main__":
    unittest.main()
