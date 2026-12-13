"""Nova Search integration checks use only synthetic documents."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

COMMAND = Path(__file__).resolve().parents[2] / "home/.config/hypr/scripts/aurora-command.py"


class Search(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.docs = self.home / "Documents"
        self.docs.mkdir()
        self.cache = self.home / "cache"

    def call(self, *args):
        env = dict(os.environ, HOME=str(self.home), XDG_CACHE_HOME=str(self.cache))
        return json.loads(subprocess.check_output([sys.executable, COMMAND, *args], env=env))

    def names(self, query):
        return [r["name"] for r in self.call("search", query)["rows"] if r["sectionLabel"] == "Files"]

    def test_index(self):
        note = self.docs / "Café notes.md"
        note.write_text("An emerald lighthouse")
        (self.docs / ".hidden.txt").write_text("emerald")
        (self.docs / "shortcut").symlink_to(note)
        downloads = self.home / "Downloads"
        downloads.mkdir()
        (downloads / "todo.txt").write_text("emerald")
        with zipfile.ZipFile(self.docs / "log.docx", "w") as archive:
            archive.writestr("word/document.xml", "<w><t>violet blossom</t></w>")
        self.assertEqual(self.call("refresh")["status"], "ready")
        self.assertEqual(self.call("refresh")["status"], "fresh")
        self.assertEqual(self.names("files notes CAFÉ"), [note.name])
        self.assertEqual(self.names("content light emerald"), [note.name])
        self.assertEqual(self.names("content emerald"), [note.name])
        self.assertEqual(self.names("violet"), ["log.docx"])
        self.assertEqual(self.names("files shortcut"), [])
        self.assertIn("todo.txt", self.names("recent"))
        self.assertEqual(self.names("todo.txt"), ["todo.txt"])
        note.write_text("replacement")
        (self.cache / "nova/search/complete").unlink()
        self.call("refresh")
        self.assertEqual(self.names("content emerald"), [])
        self.assertEqual(self.names("content replacement"), [note.name])
        note.unlink()
        self.assertEqual(self.names("recent café"), [])

    def test_calculations(self):
        for query, value in [("12 mi to km", "19.312128"), ("=32 F in C", "0"), ("=7*6", "42")]:
            self.assertEqual(self.call("search", query)["rows"][0]["exec"], "aurora-calc:" + value)
        self.assertEqual(self.call("search", "=1 kg in km")["rows"], [])
