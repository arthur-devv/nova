"""Shared test support: temporary HOME/XDG tree and a local Nova Paths stand-in."""

import json
import os
import pathlib
import shutil
import sys
import tempfile
import types
import unittest

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
LIB = ROOT / "home" / ".local" / "lib" / "nova"
CLI = ROOT / "home" / ".local" / "bin" / "nova-settings"
SCHEMA = ROOT / "home" / ".local" / "share" / "nova" / "settings.schema.json"
FIXTURES = HERE / "fixtures"

if str(LIB) not in sys.path:
    sys.path.insert(0, str(LIB))


def _state(area):
    """Stand-in for novapaths.state(area), following CONTRACTS.md C1."""
    base = os.environ.get("XDG_STATE_HOME", "")
    if not base or not os.path.isabs(base):
        base = os.path.join(os.path.expanduser("~"), ".local", "state")
    folder = pathlib.Path(base) / "nova" / area
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    return folder


_stand_in = types.ModuleType("novapaths")
_stand_in.state = _state
sys.modules["novapaths"] = _stand_in

import novasettings  # noqa: E402


class TempHome(unittest.TestCase):
    """Each test gets a fresh HOME with XDG folders inside it."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="nova-settings-test-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = pathlib.Path(self.tmp) / "home"
        self.home.mkdir()
        self.env = {
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.home / ".config"),
            "XDG_STATE_HOME": str(self.home / ".local" / "state"),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
        }
        saved = {k: os.environ.get(k) for k in self.env}
        os.environ.update(self.env)
        self.addCleanup(self._restore, saved)
        self.v2 = self.home / ".config" / "nova" / "settings.json"
        self.v1 = self.home / ".config" / "hypr" / "settings.json"
        self.last_good = self.home / ".local" / "state" / "nova" / "settings" / "last-good.json"

    @staticmethod
    def _restore(saved):
        for key, value in saved.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value

    def write(self, path, obj_or_text):
        path.parent.mkdir(parents=True, exist_ok=True)
        text = obj_or_text if isinstance(obj_or_text, (str, bytes)) else json.dumps(obj_or_text)
        path.write_bytes(text if isinstance(text, bytes) else text.encode())
        return path

    def write_v1_fixture(self):
        text = (FIXTURES / "v1-full.json").read_text().replace("@HOME@", str(self.home))
        return self.write(self.v1, text)

    @staticmethod
    def errors(diags):
        return [d for d in diags if d["level"] == "error"]


def load_cases():
    return json.loads((FIXTURES / "v2-cases.json").read_text())
