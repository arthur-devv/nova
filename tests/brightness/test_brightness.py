"""Exercise the linked display helper without touching hardware."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[2] / "home/.config/hypr/scripts"
spec = importlib.util.spec_from_file_location("desktop_settings", SCRIPTS / "desktop-settings.py")
settings = importlib.util.module_from_spec(spec)
with patch.object(sys, "path", [str(SCRIPTS), *sys.path]):
    spec.loader.exec_module(settings)


class BrightnessTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        env = patch.dict(os.environ, HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name)
        env.start()
        self.addCleanup(env.stop)
        self.serial = "first"
        self.calls = []
        self.fail = False
        mock = patch.object(settings, "run", self.command)
        mock.start()
        self.addCleanup(mock.stop)

    def command(self, args, timeout=8):
        self.calls.append(args)
        if args[0] == "hyprctl":
            return json.dumps([{"name": "DP-1", "serial": self.serial}])
        if "detect" in args:
            return f"Display 1\nI2C bus: /dev/i2c-6\nMonitor: PANEL:{self.serial}"
        if self.fail:
            raise subprocess.CalledProcessError(1, args)
        if "getvcp" in args:
            return "VCP 10 C 120 200"
        if "setvcp" in args:
            return ""
        raise ValueError(args)

    def test_warm_write_uses_display_range_and_verifies(self):
        self.assertEqual(settings.linked_brightness()["brightness"], 60)
        self.calls.clear()
        self.assertEqual(settings.linked_brightness(35)["brightness"], 35)
        self.assertEqual(self.calls, [["hyprctl", "monitors", "-j"],
            ["ddcutil", "--bus", "6", "--skip-ddc-checks", "--verify", "setvcp", "10", "70"]])

    def test_reconnect_and_failure_invalidate_routes(self):
        settings.linked_brightness()
        self.serial = "replacement"
        settings.linked_brightness(45)
        self.assertEqual(sum("detect" in c for c in self.calls), 2)
        self.fail = True
        self.assertTrue(settings.linked_brightness(50)["error"])
        self.fail = False
        self.assertFalse(settings.linked_brightness()["error"])
        self.assertEqual(sum("detect" in c for c in self.calls), 3)

    def test_reject_invalid_levels(self):
        for level in (-1, 101):
            with self.assertRaises(ValueError):
                settings.linked_brightness(level)
        self.assertFalse(any("setvcp" in c for c in self.calls))
