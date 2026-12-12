"""CR-026 acceptance tests (AT-xx). Fakes for pactl/playerctl/ffmpeg/systemctl come first on PATH."""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL = ROOT / "home/.config/hypr/scripts/quickshell"
VOL, MUS = SHELL / "volume", SHELL / "music"


def original(name):
    for base in (Path("/mission/inbox"), VOL):
        if (base / name).is_file():
            return base / name
    raise unittest.SkipTest(name + " not found")


PACTL = r'''#!/bin/bash
echo "$*" >> "$FAKE_DIR/pactl.log"
[ -e "$FAKE_DIR/pactl.hang" ] && exec sleep 30
[ -e "$FAKE_DIR/pactl.fail" ] && exit 1
case "$*" in
  "--format=json list sinks") cat "$FAKE_DIR/sinks.json";;
  "--format=json list sources") cat "$FAKE_DIR/sources.json";;
  "--format=json list sink-inputs") cat "$FAKE_DIR/inputs.json";;
  "get-default-sink") echo "$DEFSINK";;
  "get-default-source") echo "$DEFSOURCE";;
esac
exit 0
'''
PLAYERCTL = r'''#!/bin/bash
echo "$*" >> "$FAKE_DIR/playerctl.log"
[ -e "$FAKE_DIR/playerctl.fail" ] && exit 1
[ "$3" = "xesam:url" ] && { cat "$FAKE_DIR/url" 2>/dev/null || exit 1; }
exit 0
'''
FFMPEG = r'''#!/bin/bash
echo "$#|${@: -5:1}|${@: -1}" >> "$FAKE_DIR/ffmpeg.log"
if [ -e "$FAKE_DIR/ffmpeg.empty" ]; then : > "${@: -1}"; else echo JPEGDATA > "${@: -1}"; fi
'''
SYSTEMCTL = '#!/bin/bash\necho "$*" >> "$FAKE_DIR/systemctl.log"\n'


def vol(pct, chans=("front-left", "front-right")):
    return {c: {"value": int(p * 655.36), "value_percent": f"{p}%"} for c, p in zip(chans, pct)}


SINKS = [
    {"index": 1, "name": "alsa_output.hdmi-stereo", "description": "Display Audio", "mute": False,
     "volume": vol([40, 41]), "active_port": "hdmi-output-0", "ports": [{"name": "hdmi-output-0"}],
     "properties": {}},
    {"index": 2, "name": "alsa_output.usb-headset", "description": "Zed Headset", "mute": True,
     "volume": vol([100, 100]), "active_port": "analog-output-headset",
     "properties": {"device.form_factor": "headset"}},
]
SOURCES = [
    {"index": 5, "name": "alsa_output.usb-headset.monitor", "description": "Monitor of Zed", "mute": False,
     "volume": vol([100, 100]), "monitor_of_sink": 2, "properties": {"device.class": "monitor"}},
    {"index": 6, "name": "alsa_input.usb-mic", "description": "Desk Mic", "mute": False,
     "volume": vol([75]), "properties": {}},
]
INPUTS = [
    {"index": 20, "sink": 1, "mute": False, "corked": True, "volume": vol([100, 100]),
     "properties": {"application.name": "Zeta Player", "media.name": "Song", "application.icon_name": "zeta"}},
    {"index": 21, "sink": 2, "mute": True, "corked": False, "volume": vol([30, 31]),
     "properties": {"application.name": "Alpha", "media.name": "Tab"}},
]


class Env(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.fake = self.tmp / "fake"
        self.fake.mkdir()
        self.bin = self.tmp / "bin"
        self.bin.mkdir()
        for name, body in (("pactl", PACTL), ("playerctl", PLAYERCTL), ("ffmpeg", FFMPEG), ("systemctl", SYSTEMCTL)):
            p = self.bin / name
            p.write_text(body)
            p.chmod(0o755)
        for name, data in (("sinks", SINKS), ("sources", SOURCES), ("inputs", INPUTS)):
            (self.fake / f"{name}.json").write_text(json.dumps(data))
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.env = {
            "PATH": f"{self.bin}:/usr/bin:/bin", "HOME": str(self.home), "FAKE_DIR": str(self.fake),
            "XDG_CONFIG_HOME": str(self.home / "cfg"), "XDG_STATE_HOME": str(self.home / "state"),
            "XDG_CACHE_HOME": str(self.home / "cache"), "DEFSINK": "alsa_output.usb-headset",
            "DEFSOURCE": "alsa_input.usb-mic", "LANG": "C.UTF-8",
        }

    def log(self, name):
        p = self.fake / f"{name}.log"
        return p.read_text().splitlines() if p.exists() else []

    def sh(self, script, *args):
        return subprocess.run(["bash", str(script), *args], env=self.env, capture_output=True, text=True, timeout=20)

    def get_data(self, extra=None):
        code = "import sys,json;sys.path.insert(0,sys.argv[1]);import get_audio_state as g;print(json.dumps(g.get_data()))"
        env = dict(self.env, **(extra or {}))
        r = subprocess.run([sys.executable, "-c", code, str(VOL)], env=env, capture_output=True, text=True, timeout=20)
        return json.loads(r.stdout)


class TestState(Env):
    def test_at01_state(self):
        d = self.get_data()
        self.assertNotIn("error", d)
        self.assertEqual([o["name"] for o in d["outputs"]], ["alsa_output.usb-headset", "alsa_output.hdmi-stereo"])
        head, hdmi = d["outputs"]
        self.assertEqual(head, {"id": 2, "name": "alsa_output.usb-headset", "description": "Zed Headset",
                                "volume": 100, "mute": True, "is_default": True, "icon": "audio-headphones"})
        self.assertEqual((hdmi["icon"], hdmi["volume"], hdmi["is_default"]), ("video-display", 41, False))
        self.assertEqual(len(d["inputs"]), 1)
        mic = d["inputs"][0]
        self.assertEqual((mic["name"], mic["icon"], mic["volume"], mic["is_default"]),
                         ("alsa_input.usb-mic", "audio-input-microphone", 75, True))
        self.assertEqual([a["app"] for a in d["apps"]], ["Alpha", "Zeta Player"])
        zeta = d["apps"][1]
        self.assertEqual(zeta, {"id": 20, "name": "Song", "app": "Zeta Player", "description": "Zeta Player",
                                "icon": "zeta", "volume": 100, "mute": False, "sink": 1})
        self.assertEqual(d["apps"][0]["icon"], "")

    def test_at02_errors(self):
        (self.fake / "pactl.fail").write_text("")
        for d in (self.get_data(), ):
            self.assertEqual(d, {"error": "Sound service unavailable. Reconnecting…", "outputs": [], "inputs": [], "apps": []})
        (self.bin / "pactl").unlink()
        self.assertEqual(self.get_data()["outputs"], [])
        self.assertIn("error", self.get_data())

    def test_at11_descriptions_and_hang(self):
        d = self.get_data()
        self.assertEqual(sorted(o["description"] for o in d["outputs"]), ["Display Audio", "Zed Headset"])
        (self.fake / "pactl.hang").write_text("")
        t = time.time()
        d = self.get_data()
        self.assertLess(time.time() - t, 2.5)
        self.assertEqual(d["error"], "Sound service unavailable. Reconnecting…")

    def test_at03_policy(self):
        d = self.tmp / "pol"
        d.mkdir()
        shutil.copy(original("audio_policy.py"), d)
        shutil.copy(VOL / "get_audio_state.py", d)
        env = dict(self.env, AURORA_CONFIG_ROOT=str(self.tmp / "ac"), AURORA_CACHE_ROOT=str(self.tmp / "acache"))
        r = subprocess.run([sys.executable, str(d / "audio_policy.py"), "state"], env=env, capture_output=True, text=True, timeout=20)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(len(json.loads(r.stdout)["outputs"]), 2)


class TestControl(Env):
    def ctl(self, *a):
        return self.sh(VOL / "audio_control.sh", *a)

    def test_at04_mapping(self):
        cases = [
            (("set-volume", "sink", "s1", "55"), ["set-sink-volume s1 55%"]),
            (("set-volume", "source", "m1", "0"), ["set-source-volume m1 0%"]),
            (("set-volume", "sink-input", "21", "150"), ["set-sink-input-volume 21 150%"]),
            (("toggle-mute", "sink", "s1", ""), ["set-sink-mute s1 toggle"]),
            (("toggle-mute", "source", "m1"), ["set-source-mute m1 toggle"]),
            (("toggle-mute", "sink-input", "21", ""), ["set-sink-input-mute 21 toggle"]),
            (("set-mute", "sink", "s1", "1"), ["set-sink-mute s1 1"]),
            (("set-mute", "sink-input", "3", "0"), ["set-sink-input-mute 3 0"]),
            (("set-default", "source", "m1", ""), ["set-default-source m1"]),
        ]
        for args, expected in cases:
            (self.fake / "pactl.log").unlink(missing_ok=True)
            r = self.ctl(*args)
            self.assertEqual((r.returncode, json.loads(r.stdout)), (0, {"ok": True}), args)
            self.assertEqual(self.log("pactl"), expected, args)
        (self.fake / "pactl.log").unlink()
        self.assertEqual(self.ctl("set-default", "sink", "s1", "").returncode, 0)
        self.assertEqual(self.log("pactl"), ["set-default-sink s1", "--format=json list sink-inputs",
                                             "move-sink-input 20 s1", "move-sink-input 21 s1"])
        (self.fake / "pactl.fail").write_text("")
        r = self.ctl("set-volume", "sink", "gone", "10")
        self.assertEqual((r.returncode, json.loads(r.stdout)), (1, {"error": "That device is no longer available."}))

    def test_at05_invalid(self):
        bad = [("set-volume", "sink", "a;b", "5"), ("set-volume", "sink", "", "5"), ("set-volume", "sink", "a" * 300, "5"),
               ("set-volume", "sink-input", "x", "5"), ("set-volume", "sink", "s", "151"),
               ("set-volume", "sink", "s", "-1"), ("set-volume", "sink", "s", "1.5"), ("set-volume", "sink", "s", ""),
               ("set-mute", "sink", "s", "2"), ("set-default", "sink-input", "3", ""), ("bogus", "sink", "s", ""),
               ("toggle-mute", "card", "s", ""), ("toggle-mute", "sink")]
        for args in bad:
            r = self.ctl(*args)
            self.assertEqual(r.returncode, 2, args)
            self.assertIn("error", json.loads(r.stdout))
        self.assertEqual(self.log("pactl"), [])


class TestPlayer(Env):
    def seek(self, *a):
        return self.sh(MUS / "player_control.sh", "seek", *a)

    def test_at06(self):
        self.assertEqual(self.seek("50", "200", "spotify").returncode, 0)
        self.assertEqual(self.seek("25", "181.6", "spotify").returncode, 0)
        self.assertEqual(self.log("playerctl"), ["--player=spotify position 100.0", "--player=spotify position 45.4"])
        n = len(self.log("playerctl"))
        for a in (("101", "200", "spotify"), ("-1", "200", "spotify"), ("x", "200", "spotify"), ("50", "0", "spotify"),
                  ("50", "abc", "spotify"), ("50", "200", "a b"), ("50", "200", "a;b"), ("50", "200", ""), ("nan", "200", "s")):
            self.assertEqual(self.seek(*a).returncode, 2, a)
        self.assertEqual(self.sh(MUS / "player_control.sh", "seek").returncode, 2)
        self.assertEqual(len(self.log("playerctl")), n)
        (self.fake / "playerctl.fail").write_text("")
        self.assertEqual(self.seek("50", "200", "spotify").returncode, 1)


class TestEqualizer(Env):
    def eq(self, *a):
        return self.sh(MUS / "equalizer.sh", *a)

    def get(self):
        return json.loads(self.eq("get").stdout)

    def test_at07(self):
        d = self.get()
        self.assertEqual([d[f"b{i}"] for i in range(1, 11)], [0] * 10)
        self.assertEqual((d["preset"], d["pending"]), ("Flat", False))
        self.assertEqual(self.eq("set_band", "3", "4").returncode, 0)
        d = self.get()
        self.assertEqual((d["b3"], d["preset"], d["pending"]), (4, "Custom", True))
        dropin = self.home / "cfg/pipewire/pipewire.conf.d/60-nova-equalizer.conf"
        self.assertFalse(dropin.exists())
        r = self.eq("apply")
        self.assertEqual(json.loads(r.stdout), {"ok": True})
        text = dropin.read_text()
        self.assertEqual(text.count("bq_peaking"), 10)
        self.assertIn('"Freq" = 125 "Q" = 1.0 "Gain" = 4.0', text)
        self.assertEqual(text.count('"Gain" = 0.0'), 9)
        for s in ("Nova Equalizer", "Audio/Sink", "libpipewire-module-filter-chain"):
            self.assertIn(s, text)
        saved = json.loads((self.home / "cfg/nova/equalizer.json").read_text())
        self.assertEqual(saved["bands"][2], 4)
        self.assertFalse(self.get()["pending"])
        self.assertEqual(self.log("systemctl"), ["--user try-restart pipewire.service pipewire-pulse.service"])
        self.eq("apply")
        self.assertEqual(len(self.log("systemctl")), 1)
        self.eq("set_band", "3", "0")
        self.assertEqual(self.get()["preset"], "Flat")
        self.eq("apply")
        self.assertFalse(dropin.exists())
        self.assertEqual(len(self.log("systemctl")), 2)
        self.eq("apply")
        self.assertEqual(len(self.log("systemctl")), 2)

    def test_preset(self):
        self.assertEqual(self.eq("set_preset", "Bass").returncode, 0)
        d = self.get()
        self.assertEqual((d["b2"], d["preset"], d["pending"]), (5, "Bass", True))
        self.assertEqual(self.eq("set_preset", "Nope").returncode, 2)

    def test_at08(self):
        for a in (("set_band", "0", "1"), ("set_band", "11", "1"), ("set_band", "1", "13"), ("set_band", "1", "-13"),
                  ("set_band", "1", "1.5"), ("set_band", "a", "1"), ("set_band", "1"), ("nope",), ()):
            r = self.eq(*a)
            self.assertEqual(r.returncode, 2, a)
            self.assertIn("error", json.loads(r.stdout))
        self.assertFalse((self.home / "state").exists())

    def test_file_error_exit1(self):
        (self.home / "cfg").write_text("file in the way")
        self.eq("set_band", "1", "2")
        self.assertEqual(self.eq("apply").returncode, 1)


class TestMusicInfo(Env):
    def info(self):
        r = self.sh(MUS / "music_info.sh")
        self.assertEqual(r.returncode, 0)
        return json.loads(r.stdout)["artUrl"]

    def test_at09(self):
        track = self.tmp / "my music" / "a b.mp3"
        track.parent.mkdir()
        track.write_text("x")
        (self.fake / "url").write_text("file://" + str(track).replace(" ", "%20") + "\n")
        art = self.info()
        self.assertTrue(art.startswith(str(self.home / "cache/nova/media/cover-")) and art.endswith(".jpg"))
        self.assertTrue(Path(art).is_file())
        self.assertEqual(len(self.log("ffmpeg")), 1)
        self.assertIn("|" + str(track) + "|", self.log("ffmpeg")[0])
        self.assertEqual(self.info(), art)
        self.assertEqual(len(self.log("ffmpeg")), 1)
        (self.fake / "url").write_text("https://open.spotify.com/track/x\n")
        self.assertEqual(self.info(), "")
        (self.fake / "url").write_text("file:///does/not/exist.mp3\n")
        self.assertEqual(self.info(), "")
        (self.fake / "url").write_text("file://relative.mp3\n")
        self.assertEqual(self.info(), "")
        (self.fake / "playerctl.fail").write_text("")
        self.assertEqual(self.info(), "")

    def test_at12_empty(self):
        track = self.tmp / "t.mp3"
        track.write_text("x")
        (self.fake / "url").write_text(f"file://{track}\n")
        (self.fake / "ffmpeg.empty").write_text("")
        self.assertEqual(self.info(), "")
        media = self.home / "cache/nova/media"
        self.assertEqual(list(media.iterdir()), [])


class TestStatic(unittest.TestCase):
    def test_at10(self):
        files = [p for p in SHELL.rglob("*") if p.is_file() and p.suffix in (".sh", ".py")]
        self.assertGreaterEqual(len(files), 9)
        for p in files:
            text = p.read_text()
            for bad in ("eval ", "eval(", "bash -c", "sh -c", "shell=True"):
                self.assertNotIn(bad, text, f"{p.name}: {bad}")
            if p.suffix == ".sh":
                self.assertEqual(subprocess.run(["bash", "-n", str(p)]).returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
