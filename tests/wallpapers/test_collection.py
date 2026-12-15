import importlib.util
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

REPO = Path(__file__).resolve().parents[2]
SCRIPTS = REPO / "home/.config/hypr/scripts"


class CollectionTest(unittest.TestCase):
    def setUp(self):
        spec = importlib.util.spec_from_file_location("appearance", SCRIPTS / "aurora-appearance.py")
        self.app = app = importlib.util.module_from_spec(spec)
        with patch.object(sys, "path", [str(SCRIPTS), *sys.path]):
            spec.loader.exec_module(app)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        app.ROOT = Path(tmp.name)
        app.FILE = app.ROOT / "appearance.json"
        app.CACHE = app.ROOT / "cache.png"
        app.POINTER = app.ROOT / "pointer"
        app.run = Mock()
        app.wallpaper_folder = lambda: REPO / "assets/wallpapers"
        app.write(app.FILE, {"rounding": 12, "borderWidth": 2})

    def test_collection(self):
        app = self.app
        items = app.collection()["items"]
        self.assertEqual([i["name"] for i in items], ["Charcoal", "Orbit", "Tide", "Ember", "Onyx", "Midnight"])
        for item in items:
            image = Path(item["path"]).read_bytes()
            self.assertEqual(struct.unpack(">II", image[16:24]), (3840, 2160))
            self.assertEqual(app.collection(item["key"])["current"], item["path"])
            self.assertEqual(app.CACHE.read_bytes(), image)
            self.assertEqual(app.POINTER.read_text().strip(), item["path"])
            self.assertEqual(app.read(app.FILE), dict(rounding=12, borderWidth=2, wallpaper=item["path"]))

    def test_rejected_switch_preserves_selection(self):
        app = self.app
        app.collection("orbit")
        before = {p: p.read_bytes() for p in (app.FILE, app.CACHE, app.POINTER)}
        app.run.side_effect = OSError("offline")
        with self.assertRaises(OSError):
            app.collection("ember")
        app.wallpaper_folder = lambda: app.ROOT
        with self.assertRaises(ValueError):
            app.collection("tide")
        self.assertEqual(before, {p: p.read_bytes() for p in before})
