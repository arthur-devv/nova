"""Power profile through power-profiles-daemon or the firmware profile (B3)."""

import re
from pathlib import Path

from .source import Source
from .util import read_text

PROFILES = ("power-saver", "balanced", "performance")
FIRMWARE_MAP = {"low-power": "power-saver", "balanced": "balanced",
                "performance": "performance"}
SWITCH_NEEDS_PPD = "profile switching needs power-profiles-daemon"
INTERVAL = 30.0
_LIST_LINE = re.compile(r"^\s*\*?\s*([a-z-]+):\s*$")


class ProfileSource(Source):
    name = "profile"

    def __init__(self, root: Path, runner=None):
        super().__init__()
        self.platform = Path(root) / "sys/firmware/acpi/platform_profile"
        self.runner = runner
        self.backend = None  # "ppd", "firmware" or None

    def interval(self, now: float):
        return INTERVAL

    def _read(self):
        self.backend = None
        result = self._read_ppd()
        if result is not None:
            self.backend = "ppd"
            return result
        result = self._read_firmware()
        if result is not None:
            self.backend = "firmware"
        return result

    def _run(self, argv):
        if self.runner is None:
            return None
        try:
            res = self.runner.run(argv)
        except Exception:  # missing command, timeout, disabled exec
            return None
        return res.stdout if res.returncode == 0 else None

    def _read_ppd(self):
        active = self._run(["powerprofilesctl", "get"])
        if active is None or active.strip() not in PROFILES:
            return None
        listing = self._run(["powerprofilesctl", "list"])
        choices = []
        if listing:
            for line in listing.splitlines():
                match = _LIST_LINE.match(line)
                if match and match.group(1) in PROFILES:
                    choices.append(match.group(1))
        choices = [p for p in PROFILES if p in choices] or list(PROFILES)
        return {"active": active.strip(), "choices": choices}

    def _read_firmware(self):
        text = read_text(self.platform)
        if text is None:
            return None
        if text not in FIRMWARE_MAP:
            raise ValueError("unsupported platform profile")
        choices_text = read_text(self.platform.with_name("platform_profile_choices"))
        mapped = {FIRMWARE_MAP[c] for c in (choices_text or "").split() if c in FIRMWARE_MAP}
        choices = [p for p in PROFILES if p in mapped] or list(PROFILES)
        return {"active": FIRMWARE_MAP[text], "choices": choices}

    def set_profile(self, value, now: float):
        """Returns (ok, error)."""
        if value not in PROFILES:
            return False, "invalid profile"
        if self.backend is None:
            self.refresh(now)
        if self.backend != "ppd":
            if self.backend == "firmware":
                return False, SWITCH_NEEDS_PPD
            return False, "power profiles are not available"
        if self._run(["powerprofilesctl", "set", value]) is None:
            return False, "powerprofilesctl failed"
        self.refresh(now)
        return True, None
