"""CR-009 unit tests (U): AT-01, 02, 04, 05, 07, 08, 15, 17."""
import io
import json
import subprocess
import unittest
from contextlib import redirect_stderr

from support import FakeStream, TempCase  # noqa: F401  (support puts the package on sys.path)
from novastatus.audio import AudioSource, parse_volume
from novastatus.bluetooth import BluetoothSource
from novastatus.eventsource import BACKOFF_MAX
from novastatus.keyboard import KeyboardSource, short_code
from novastatus.network import NetworkSource, split_terse
from novastatus.util import CommandResult

SSID = "Café:Guest"
ESC_SSID = "Café\\:Guest"
SECRET_DEVICE = "Secret-Buds-77"


class ScriptRunner:
    """Answers commands from a handler(argv) -> (code, text) | raises; hands out streams."""

    def __init__(self, handler, streams=()):
        self.handler = handler
        self.calls = []
        self.streams = list(streams)

    def run(self, argv, timeout=3.0):
        argv = list(argv)
        self.calls.append(argv)
        return CommandResult(*self.handler(argv))

    def stream(self, argv):
        self.calls.append(list(argv))
        if not self.streams:
            raise FileNotFoundError(argv[0])
        item = self.streams.pop(0)
        if isinstance(item, Exception):
            raise item
        return item


def nm_runner(state="connected", wifi="enabled", wwan="enabled", active="", wifi_list="",
              streams=()):
    def handler(argv):
        if argv[:6] == ["nmcli", "-t", "-f", "STATE", "general", "status"]:
            return 0, state + "\n"
        if "radio" in argv and "all" in argv:
            return 0, f"{wifi}:{wwan}\n"
        if "connection" in argv:
            return 0, active
        if "wifi" in argv and "list" in argv:
            return 0, wifi_list
        raise AssertionError(argv)
    return ScriptRunner(handler, streams)


_OPEN = []


def read_network(**kwargs):
    stream = FakeStream()  # a live monitor, so no restart deadline is pending
    _OPEN.append(stream)
    source = NetworkSource(nm_runner(streams=[stream], **kwargs))
    source.start(0.0)
    return source


class TestNetwork(unittest.TestCase):
    def tearDown(self):
        while _OPEN:
            _OPEN.pop().close()

    def test_at01_terse_split(self):  # AT-01
        self.assertEqual(split_terse("a\\:b:c\\\\d:"), ["a:b", "c\\d", ""])

    def test_at01_wifi_with_escaped_colon(self):  # AT-01
        source = read_network(
            active="Home:802-11-wireless:wlan0:activated:yes:no:no\n",
            wifi_list=f"*:{ESC_SSID}:67\n :Other:90\n")
        snap = source.snapshot()
        self.assertTrue(snap["available"])
        self.assertEqual({k: snap[k] for k in ("state", "kind", "name", "signal", "wifiEnabled", "airplane")},
                         {"state": "connected", "kind": "wifi", "name": SSID, "signal": 67,
                          "wifiEnabled": True, "airplane": False})

    def test_at01_ethernet(self):  # AT-01
        source = read_network(
            active="Wired:802-3-ethernet:enp3s0:activated:yes:no:no\nlo:loopback:lo:activated:no:no:no\n")
        snap = source.snapshot()
        self.assertEqual((snap["state"], snap["kind"], snap["name"], snap["signal"]),
                         ("connected", "ethernet", "Wired", None))

    def test_at01_vpn_over_wifi(self):  # AT-01
        source = read_network(
            active=("Office:wireguard:wg0:activated:yes:no:no\n"
                    "Home:802-11-wireless:wlan0:activated:no:no:no\n"),
            wifi_list="*:Home:44\n")
        snap = source.snapshot()
        self.assertEqual((snap["kind"], snap["name"], snap["signal"]), ("vpn", "Home", 44))

    def test_at01_openvpn_flag_over_ethernet(self):  # AT-01
        source = read_network(
            active=("Work:vpn:--:activated:no:no:yes\nWired:802-3-ethernet:eth0:activated:yes:no:no\n"))
        snap = source.snapshot()
        self.assertEqual((snap["kind"], snap["name"], snap["signal"]), ("vpn", "Wired", None))

    def test_at01_connecting(self):  # AT-01
        source = read_network(state="connecting",
                              active="Home:802-11-wireless:wlan0:activating:no:no:no\n",
                              wifi_list=" :Home:0\n")
        snap = source.snapshot()
        self.assertEqual((snap["state"], snap["kind"]), ("connecting", "wifi"))
        self.assertIsNone(snap["signal"])
        self.assertEqual(source._interval_due, 60.0)  # not connected: no fast signal polling

    def test_at01_disconnected_wifi_off_airplane(self):  # AT-01
        snap = read_network(state="disconnected", wifi="enabled").snapshot()
        self.assertEqual((snap["state"], snap["kind"], snap["name"], snap["wifiEnabled"], snap["airplane"]),
                         ("disconnected", None, None, True, False))
        snap = read_network(state="disconnected", wifi="disabled", wwan="enabled").snapshot()
        self.assertEqual((snap["wifiEnabled"], snap["airplane"]), (False, False))
        snap = read_network(state="disconnected", wifi="disabled", wwan="disabled").snapshot()
        self.assertEqual((snap["wifiEnabled"], snap["airplane"]), (False, True))

    def test_at01_no_default_connection_means_no_kind(self):  # AT-01
        snap = read_network(active="Wired:802-3-ethernet:eth0:activated:no:no:no\n").snapshot()
        self.assertEqual((snap["state"], snap["kind"], snap["name"]), ("connected", None, None))

    def test_at01_signal_clamped_and_device_name_checked(self):  # AT-01
        source = read_network(active="Home:802-11-wireless:wlan0:activated:yes:no:no\n",
                              wifi_list="*:Home:250\n")
        self.assertEqual(source.snapshot()["signal"], 100)
        source = read_network(active="Evil:802-11-wireless:--bad:activated:yes:no:no\n",
                              wifi_list="*:Home:50\n")
        self.assertEqual(source.snapshot()["name"], "Evil")
        self.assertFalse(any("ifname" in call for call in source.runner.calls))

    def test_at02_missing_and_not_running(self):  # AT-02
        def missing(argv):
            raise FileNotFoundError("nmcli")
        source = NetworkSource(ScriptRunner(missing))
        source.start(0.0)
        self.assertFalse(source.snapshot()["available"])
        self.assertIsNone(source.snapshot()["error"])
        not_running = NetworkSource(ScriptRunner(lambda argv: (8, "")))
        not_running.start(0.0)
        self.assertFalse(not_running.snapshot()["available"])
        text_only = NetworkSource(ScriptRunner(lambda argv: (0, "NetworkManager is not running.\n")))
        text_only.start(0.0)
        self.assertFalse(text_only.snapshot()["available"])

    def test_at17_intervals_and_backoff(self):  # AT-17
        source = read_network(active="Wired:802-3-ethernet:eth0:activated:yes:no:no\n")
        source.start(100.0)
        self.assertEqual(source.next_due, 160.0)
        wifi = NetworkSource(nm_runner(active="Home:802-11-wireless:wlan0:activated:yes:no:no\n",
                                       wifi_list="*:Home:50\n"))
        wifi.start(0.0)
        self.assertEqual(wifi._interval_due, 15.0)
        self.assertEqual(wifi.next_due, 5.0)  # no nmcli monitor here: the first restart comes first
        # missing nmcli: stream starts fail, back-off 5, 10, 20, 40, 60, 60
        now, gaps = 0.0, []
        for _ in range(6):
            due = wifi._retry_due
            if due is None:
                break
            gaps.append(due - now)
            now = due
            wifi.on_timer(now)
        self.assertEqual(gaps, [5.0, 10.0, 20.0, 40.0, BACKOFF_MAX, BACKOFF_MAX])

    def test_at03_debounce_and_restart_with_fake_stream(self):  # AT-03 (unit part)
        stream = FakeStream()
        self.addCleanup(stream.close)
        runner = nm_runner(active="Wired:802-3-ethernet:eth0:activated:yes:no:no\n", streams=[stream])
        source = NetworkSource(runner)
        source.start(0.0)
        reads = lambda: sum(1 for c in runner.calls if c[-2:] == ["general", "status"])
        self.assertEqual(reads(), 1)
        for t in (10.0, 10.04, 10.09):
            stream.emit(b"x\n")
            source.on_event(stream, t)
        self.assertEqual(source.next_due, 10.5)
        source.on_timer(10.5)
        self.assertEqual(reads(), 2)
        stream.b.close()
        source.on_event(stream, 20.0)
        self.assertEqual(source.event_streams(), [])
        self.assertEqual(source._retry_due, 25.0)


BT_SHOW_ON = "Controller 00:11:22:33:44:55 (public)\n\tName: host\n\tPowered: yes\n"


def bt_runner(show=BT_SHOW_ON, devices="", infos=None, rc=0):
    infos = infos or {}

    def handler(argv):
        args = argv[1:]
        if args == ["show"]:
            return rc, show
        if args == ["devices", "Connected"]:
            return 0, devices
        if args[0] == "info":
            return 0, infos[args[1]]
        raise AssertionError(argv)
    return ScriptRunner(handler)


class TestBluetooth(unittest.TestCase):
    def test_at04_powered_off(self):  # AT-04
        source = BluetoothSource(bt_runner(show=BT_SHOW_ON.replace("yes", "no")))
        source.start(0.0)
        snap = source.snapshot()
        self.assertEqual((snap["available"], snap["powered"], snap["connected"], snap["devices"]),
                         (True, False, 0, []))

    def test_at04_two_devices(self):  # AT-04
        source = BluetoothSource(bt_runner(
            devices=f"Device AA:BB:CC:DD:EE:01 {SECRET_DEVICE}\nDevice AA:BB:CC:DD:EE:02 Mouse\n",
            infos={"AA:BB:CC:DD:EE:01": "Device AA:BB:CC:DD:EE:01\n\tIcon: audio-headset\n"
                                         "\tBattery Percentage: 0x55 (85)\n",
                   "AA:BB:CC:DD:EE:02": "Device AA:BB:CC:DD:EE:02\n\tName: Mouse\n"}))
        source.start(0.0)
        snap = source.snapshot()
        self.assertEqual(snap["connected"], 2)
        self.assertEqual(snap["devices"], [{"name": SECRET_DEVICE, "kind": "audio-headset", "battery": 85},
                                           {"name": "Mouse", "kind": None, "battery": None}])
        self.assertEqual(source.next_due, 10.0)

    def test_at04_more_than_eight_truncated(self):  # AT-04
        listing = "".join(f"Device AA:BB:CC:DD:EE:{i:02X} Dev{i}\n" for i in range(12))
        infos = {f"AA:BB:CC:DD:EE:{i:02X}": "Icon: input-mouse\n" for i in range(12)}
        source = BluetoothSource(bt_runner(devices=listing, infos=infos))
        source.start(0.0)
        snap = source.snapshot()
        self.assertEqual((snap["connected"], len(snap["devices"])), (12, 8))
        self.assertEqual(sum(1 for c in source.runner.calls if c[1] == "info"), 8)

    def test_at04_no_controller_or_missing(self):  # AT-04
        for runner in (bt_runner(show="No default controller available\n", rc=1),
                       bt_runner(show="No default controller available\n"),
                       ScriptRunner(lambda argv: (_ for _ in ()).throw(FileNotFoundError("x")))):
            source = BluetoothSource(runner)
            source.start(0.0)
            self.assertFalse(source.snapshot()["available"])

    def test_at04_bad_mac_is_never_passed_on(self):  # AT-04
        source = BluetoothSource(bt_runner(devices="Device --help Evil\n"))
        source.start(0.0)
        self.assertEqual(source.snapshot()["connected"], 0)
        self.assertFalse(any(c[1] == "info" for c in source.runner.calls))

    def test_at04_all_calls_are_argument_lists_without_shell(self):  # AT-04
        source = BluetoothSource(bt_runner())
        source.start(0.0)
        self.assertTrue(all(isinstance(c, list) and c[0] == "bluetoothctl" for c in source.runner.calls))


HYPR = {"keyboards": [
    {"address": "0x1", "name": "other-kb", "layout": "fr", "active_keymap": "French", "main": False},
    {"address": "0x2", "name": "main-kb", "layout": "us,de", "variant": ",", "active_keymap": "English (US)",
     "main": True}]}


def hypr_runner(doc=HYPR, rc=0):
    return ScriptRunner(lambda argv: (rc, json.dumps(doc)))


class TestKeyboard(unittest.TestCase):
    def test_at05_main_keyboard_chosen(self):  # AT-05
        source = KeyboardSource(hypr_runner(), socket_path="/nonexistent/sock")
        source.start(0.0)
        self.assertEqual({k: source.snapshot()[k] for k in ("layout", "short", "layouts")},
                         {"layout": "English (US)", "short": "US", "layouts": ["us", "de"]})
        self.assertEqual(source.runner.calls[0], ["hyprctl", "devices", "-j"])

    def test_at05_first_keyboard_when_no_main_and_no_layouts(self):  # AT-05
        doc = {"keyboards": [{"name": "a", "active_keymap": "German", "main": False}, {"name": "b"}]}
        source = KeyboardSource(hypr_runner(doc), socket_path="/nonexistent/sock")
        source.start(0.0)
        snap = source.snapshot()
        self.assertEqual((snap["layout"], snap["short"], snap["layouts"]), ("German", "GE", []))

    def test_at05_short_rules(self):  # AT-05
        for name, code in (("English (US)", "US"), ("German", "GE"), ("French (AZERTY)", "FR"),
                           ("English (Dvorak, intl.)", "EN"), ("Czech (qwerty)", "CZ"),
                           ("Polish (PL)", "PL"), ("Swiss (x)", "SW"), ("Y", "Y"), ("", ""),
                           ("Russian (RUS1)", "RU")):
            with self.subTest(name=name):
                self.assertEqual(short_code(name), code)

    def test_at05_outside_hyprland(self):  # AT-05
        source = KeyboardSource(hypr_runner(), socket_path=None)
        source.start(0.0)
        self.assertFalse(source.snapshot()["available"])
        self.assertEqual(source.runner.calls, [])
        env_source = KeyboardSource(hypr_runner(), env={"XDG_RUNTIME_DIR": "/run/user/1"})
        env_source.start(0.0)
        self.assertFalse(env_source.snapshot()["available"])
        self.assertEqual(KeyboardSource(None, env={"XDG_RUNTIME_DIR": "/r", "HYPRLAND_INSTANCE_SIGNATURE": "abc"}
                                        ).socket_path, "/r/hypr/abc/.socket2.sock")
        self.assertIsNone(KeyboardSource(None, env={"XDG_RUNTIME_DIR": "/r",
                                                    "HYPRLAND_INSTANCE_SIGNATURE": "../x"}).socket_path)

    def test_at06_event_updates_without_command(self):  # AT-06 (unit part)
        stream = FakeStream()
        self.addCleanup(stream.close)
        runner = hypr_runner()
        source = KeyboardSource(runner, socket_path="/x", opener=lambda path: stream)
        source.start(0.0)
        calls = len(runner.calls)
        stream.emit(b"workspace>>1\nactivelayout>>main-kb,Ger")
        source.on_event(stream, 1.0)
        self.assertEqual(source.snapshot()["layout"], "English (US)")
        stream.emit(b"man\nactivelayout>>main-kb,English (Dvorak, intl.)\nactivelayout>>kb,German\n")
        source.on_event(stream, 2.0)
        snap = source.snapshot()
        self.assertEqual((snap["layout"], snap["short"], snap["layouts"]), ("German", "GE", ["us", "de"]))
        self.assertEqual(len(runner.calls), calls)


def wp_runner(sink="Volume: 0.42\n", source="Volume: 0.80\n", inspect='  * node.description = "Speakers"\n'):
    state = {"sink": sink, "source": source, "inspect": inspect}

    def handler(argv):
        if argv[1:3] == ["get-volume", "@DEFAULT_AUDIO_SINK@"]:
            return (0, state["sink"]) if state["sink"] is not None else (1, "")
        if argv[1:3] == ["get-volume", "@DEFAULT_AUDIO_SOURCE@"]:
            return (0, state["source"]) if state["source"] is not None else (1, "")
        if argv[1:3] == ["inspect", "@DEFAULT_AUDIO_SINK@"]:
            return (0, state["inspect"]) if state["inspect"] is not None else (1, "")
        raise AssertionError(argv)
    runner = ScriptRunner(handler)
    runner.state = state
    return runner


class TestAudio(unittest.TestCase):
    def test_at07_parsing(self):  # AT-07
        self.assertEqual(parse_volume("Volume: 0.42\n"), (42, False))
        self.assertEqual(parse_volume("Volume: 1.20 [MUTED]\n"), (120, True))
        self.assertEqual(parse_volume("Volume: 0.285\n"), (29, False))   # half away from zero, exactly
        self.assertEqual(parse_volume("Volume: 0.005\n"), (1, False))
        self.assertEqual(parse_volume("Volume: 2.00\n"), (150, False))   # clamped
        self.assertEqual(parse_volume("Volume: 0.00 [MUTED]\n"), (0, True))
        with self.assertRaises(Exception):
            parse_volume("garbage")

    def test_at07_fields_and_no_source(self):  # AT-07
        source = AudioSource(wp_runner(sink="Volume: 1.20 [MUTED]\n", source=None))
        source.start(0.0)
        snap = source.snapshot()
        self.assertEqual({k: snap[k] for k in ("volume", "muted", "micVolume", "micMuted", "sinkName", "change")},
                         {"volume": 120, "muted": True, "micVolume": None, "micMuted": None,
                          "sinkName": "Speakers", "change": None})

    def test_at07_mic_and_missing_wpctl(self):  # AT-07
        source = AudioSource(wp_runner(source="Volume: 0.30 [MUTED]\n", inspect=None))
        source.start(0.0)
        snap = source.snapshot()
        self.assertEqual((snap["micVolume"], snap["micMuted"], snap["sinkName"]), (30, True, None))
        gone = AudioSource(ScriptRunner(lambda a: (_ for _ in ()).throw(FileNotFoundError("wpctl"))))
        gone.start(0.0)
        self.assertFalse(gone.snapshot()["available"])

    def test_at08_change_sequence(self):  # AT-08
        runner = wp_runner()
        source = AudioSource(runner)
        source.start(0.0)
        self.assertIsNone(source.snapshot()["change"])
        runner.state["sink"] = "Volume: 0.50\n"
        source.refresh(1.0)
        self.assertEqual(source.snapshot()["change"], {"kind": "volume", "seq": 1})
        runner.state["sink"] = "Volume: 0.50 [MUTED]\n"
        source.refresh(2.0)
        self.assertEqual(source.snapshot()["change"], {"kind": "mute", "seq": 2})
        source.refresh(3.0)
        self.assertEqual(source.snapshot()["change"], {"kind": "mute", "seq": 2})
        runner.state["source"] = "Volume: 0.80 [MUTED]\n"
        source.refresh(4.0)
        self.assertEqual(source.snapshot()["change"], {"kind": "mic-mute", "seq": 3})
        runner.state["source"] = "Volume: 0.60 [MUTED]\n"  # microphone level alone: no change record
        source.refresh(5.0)
        self.assertEqual(source.snapshot()["change"]["seq"], 3)

    def test_at12_intervals_stream_and_poll(self):  # AT-12 (unit part)
        polled = AudioSource(wp_runner())
        polled.start(100.0)
        self.assertEqual(polled.next_due, 102.0)
        stream = FakeStream()
        self.addCleanup(stream.close)
        runner = wp_runner()
        runner.streams = [stream]
        source = AudioSource(runner)
        source.start(100.0)
        self.assertEqual(source.next_due, 130.0)
        stream.emit(b"Event 'change' on sink-input #4\nEvent 'new' on card #1\n")
        source.on_event(stream, 101.0)
        self.assertEqual(source.next_due, 130.0)  # unrelated events are ignored
        stream.emit(b"Event 'change' on sink #52\n")
        source.on_event(stream, 101.0)
        self.assertAlmostEqual(source.next_due, 101.05)
        self.assertEqual(runner.calls[0], ["pactl", "subscribe"])


class TestPrivacyAndTiming(unittest.TestCase):
    def test_at15_no_log_output_with_planted_names(self):  # AT-15
        from novastatus.service import Service
        import tempfile
        planted = [SSID, SECRET_DEVICE]
        runner_nm = nm_runner(active="Home:802-11-wireless:wlan0:activated:yes:no:no\n",
                              wifi_list=f"*:{ESC_SSID}:60\n")
        sources = [NetworkSource(runner_nm),
                   BluetoothSource(bt_runner(devices=f"Device AA:BB:CC:DD:EE:01 {SECRET_DEVICE}\n",
                                             infos={"AA:BB:CC:DD:EE:01": "Icon: x\n"}))]
        # a source that fails on garbage must not echo the garbage either
        broken = BluetoothSource(ScriptRunner(lambda a: (0, f"Powered: {SECRET_DEVICE}\nDevice zz {SECRET_DEVICE}")))
        broken.name = "bt2"
        sources.append(broken)
        failing = NetworkSource(ScriptRunner(lambda a: (0, f"{SSID}\n")))
        failing.name = "net2"
        sources.append(failing)
        with tempfile.TemporaryDirectory() as tmp:
            stderr = io.StringIO()
            logged = []
            with redirect_stderr(stderr):
                service = Service(tmp, sources, log=logged.append)
                for source in sources:
                    source.start(0.0)
            published = json.dumps([s.snapshot() for s in (broken, failing)])
        for text in planted:
            self.assertNotIn(text, stderr.getvalue())
            self.assertNotIn(text, "\n".join(logged))
            self.assertNotIn(text, published)

    def test_at17_bluetooth_ten_seconds_and_timeout_message(self):  # AT-17
        def hang(argv):
            raise subprocess.TimeoutExpired(argv, 3)
        source = BluetoothSource(ScriptRunner(hang))
        source.start(50.0)
        self.assertEqual(source.next_due, 60.0)
        self.assertEqual(source.snapshot()["error"], "command timed out")

    def test_at17_keyboard_stream_backoff(self):  # AT-17
        source = KeyboardSource(hypr_runner(), socket_path="/nonexistent/sock")
        source.start(0.0)
        gaps, now = [], 0.0
        for _ in range(6):
            gaps.append(source._retry_due - now)
            now = source._retry_due
            source.on_timer(now)
        self.assertEqual(gaps, [5.0, 10.0, 20.0, 40.0, 60.0, 60.0])

    def test_at17_stable_stream_resets_backoff(self):  # AT-17
        stream = FakeStream()
        self.addCleanup(stream.close)
        runner = nm_runner(streams=[stream])
        source = NetworkSource(runner)
        source._delay = 40.0
        source.start(0.0)
        stream.b.close()
        source.on_event(stream, 100.0)
        self.assertEqual(source._retry_due, 105.0)


if __name__ == "__main__":
    unittest.main()
