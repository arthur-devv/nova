"""AT-01: the panel table. The real PanelRegistry.js is evaluated with node, or with
headless quickshell when node is missing."""
import json
import re
import subprocess
import threading
import unittest
from pathlib import Path

REGISTRY = Path(__file__).resolve().parents[2] / "home/.config/hypr/scripts/quickshell/shell/PanelRegistry.js"

EXPECTED = {
    "settings": ("settings/SettingsHome.qml", "centre", 920, 660),
    "desktopsettings": ("premium/DesktopSettings.qml", "centre", 920, 660),
    "volume": ("volume/VolumePopup.qml", "corner", 420, 580),
    "notifications": ("premium/NotificationsPopup.qml", "corner", 440, 660),
    "quietmode": ("controlcenter/QuietMode.qml", "corner", 420, 520),
    "controlcenter": ("premium/ControlPopup.qml", "corner", 440, 700),
    "music": ("music/MusicPopup.qml", "corner", 440, 620),
    "musiceffects": ("music/MusicEffects.qml", "corner", 440, 620),
    "clock": ("premium/ClockPopup.qml", "corner", 380, 440),
    "monthcalendar": ("premium/MonthPopup.qml", "centre", 880, 620),
    "calendar": ("premium/MonthPopup.qml", "centre", 880, 620),
    "agenda": ("calendar/Agenda.qml", "centre", 760, 620),
    "network": ("premium/NetworkPopup.qml", "corner", 440, 620),
    "bluetooth": ("premium/NetworkPopup.qml", "corner", 440, 620),
    "windowoverview": ("premium/WindowOverview.qml", "full", 0, 0),
    "lifedashboard": ("premium/LifeDashboard.qml", "centre", 960, 700),
    "character": ("character/CharacterPopover.qml", "centre", 760, 660),
    "clipboard": ("clipboard/ClipboardManager.qml", "centre", 680, 620),
    "monitors": ("premium/DisplayManager.qml", "centre", 860, 620),
    "tray": ("premium/TrayPopup.qml", "corner", 380, 460),
    "workspaces": ("premium/WorkspacePopup.qml", "corner", 420, 520),
    "workspace": ("premium/WorkspacePopup.qml", "corner", 420, 520),
    "traymenu": ("premium/TrayPopup.qml", "corner", 380, 460),
    "notificationactions": ("premium/NotificationActions.qml", "corner", 440, 620),
    "windowlayouts": ("premium/WindowLayouts.qml", "centre", 860, 620),
    "screenshotreview": ("premium/ScreenshotReview.qml", "centre", 900, 640),
    "characterquick": ("character/CharacterQuick.qml", "corner", 420, 560),
    "applauncher": ("applauncher/Launcher.qml", "centre", 640, 560),
    "battery": ("battery/BatteryPanel.qml", "corner", 400, 480),
    "wallpaper": ("settings/SettingsHome.qml", "centre", 920, 660),
    "advancedsettings": ("settings/SettingsPopup.qml", "centre", 880, 640),
    "guide": ("guide/GuidePanel.qml", "centre", 720, 600),
    "power": ("premium/ControlPopup.qml", "corner", 440, 700),
}
RESERVED = []


def load_registry():
    """Evaluate the registry with node if present, else with quickshell's QML engine."""
    import shutil
    import tempfile
    import os
    source = REGISTRY.read_text()
    js = source.replace(".pragma library", "")
    js += "\nvar out={};" \
          "for (var i=0;i<PANELS.length;i++) for (var j=0;j<PANELS[i].names.length;j++) out[PANELS[i].names[j]]=lookup(PANELS[i].names[j]);" \
          "out.__reserved={};for (var k=0;k<RESERVED.length;k++) out.__reserved[RESERVED[k]]=lookup(RESERVED[k]);" \
          "out.__unknown=[lookup('nosuch'),lookup('Bad Name'),lookup(''),lookup(5)];" \
          "console.log('JSON'+JSON.stringify(out));"
    node = shutil.which("node")
    if node:
        proc = subprocess.run([node, "-e", js], capture_output=True, text=True, timeout=20)
        text = proc.stdout
    else:  # QML engine fallback
        with tempfile.TemporaryDirectory() as tmp:
            qml = Path(tmp) / "r.qml"
            qml.write_text("import QtQuick\nimport Quickshell\nShellRoot { Scope { Component.onCompleted: {" + js + "\n} } }\n")
            env = dict(os.environ, QT_QPA_PLATFORM="offscreen", XDG_RUNTIME_DIR=tmp)
            proc = subprocess.Popen(["quickshell", "-n", "-p", str(qml)], env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            watchdog = threading.Timer(30, proc.kill)
            watchdog.start()
            text = ""
            for line in proc.stdout:
                text += re.sub(r"\x1b\[[0-9;]*m", "", line)
                if "JSON{" in line:
                    break
            watchdog.cancel()
            proc.kill()
            proc.wait()
    m = re.search(r"JSON(\{.*\})", text)
    if not m:
        raise RuntimeError("could not evaluate registry: " + text )
    return json.loads(m.group(1))


class RegistryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.table = load_registry()

    def test_rows(self):
        for name, (file, placement, w, h) in EXPECTED.items():
            with self.subTest(name):
                r = self.table[name]
                self.assertEqual(r["status"], "ok")
                e = r["entry"]
                self.assertEqual((e["file"], e["placement"], e["width"], e["height"]), (file, placement, w, h))
                self.assertEqual(r["name"], name)

    def test_arguments_and_resizable(self):
        t = self.table
        self.assertEqual(t["network"]["entry"]["argumentProperty"], "initialMode")
        self.assertNotIn("fixedArgument", t["network"]["entry"])
        self.assertEqual(t["bluetooth"]["entry"]["argumentProperty"], "initialMode")
        self.assertEqual(t["bluetooth"]["entry"]["fixedArgument"], "bt")
        self.assertTrue(t["character"]["entry"]["resizable"])
        self.assertEqual(t["settings"]["entry"]["argumentProperty"], "activeMode")
        self.assertNotIn("fixedArgument", t["settings"]["entry"])
        self.assertEqual(t["wallpaper"]["entry"]["argumentProperty"], "activeMode")
        self.assertEqual(t["wallpaper"]["entry"]["fixedArgument"], "appearance")
        self.assertEqual(t["advancedsettings"]["entry"]["argumentProperty"], "currentTab")
        self.assertEqual(t["guide"]["entry"]["argumentProperty"], "page")
        for name in EXPECTED:
            if name != "character":
                self.assertFalse(t[name]["entry"].get("resizable", False), name)
            if name not in ("network", "bluetooth", "settings", "wallpaper", "advancedsettings", "guide"):
                self.assertNotIn("argumentProperty", t[name]["entry"], name)

    def test_names_match_pattern(self):
        pattern = re.compile(r"^[a-z][a-z0-9-]{0,31}$")
        for name in list(EXPECTED) + RESERVED:
            self.assertRegex(name, pattern)
        self.assertEqual(set(k for k in self.table if not k.startswith("__")), set(EXPECTED))

    def test_reserved_and_unknown(self):
        for name in RESERVED:
            self.assertEqual(self.table["__reserved"][name], {"status": "not-installed", "name": name})
        self.assertEqual(self.table["__unknown"], [None, None, None, None])


if __name__ == "__main__":
    unittest.main()
