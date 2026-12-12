"""Battery and AC power from /sys/class/power_supply (B2)."""

from pathlib import Path

from .source import Source
from .util import read_int, read_text

MAX_MINUTES = 48 * 60
STATES = {
    "charging": "charging",
    "discharging": "discharging",
    "full": "full",
    "not charging": "not-charging",
}
EVENT_INTERVAL = 60.0
FALLBACK_INTERVAL = 5.0
UDEVADM = ["udevadm", "monitor", "--udev", "--subsystem-match=power_supply"]


class PowerSource(Source):
    name = "power"

    def __init__(self, root: Path, runner=None, event_stream=None):
        super().__init__()
        self.dir = Path(root) / "sys/class/power_supply"
        self.runner = runner
        self._stream = event_stream
        self._injected_stream = event_stream is not None

    # -- events ------------------------------------------------------------
    def _start(self) -> None:
        if self._stream is None and self.runner is not None:
            try:
                self._stream = self.runner.stream(UDEVADM)
            except (OSError, ValueError):
                self._stream = None  # no udevadm: fall back to 5 s polling

    def _stop(self) -> None:
        self._close_stream()

    def _close_stream(self) -> None:
        stream, self._stream = self._stream, None
        if stream is not None:
            try:
                stream.close()
            except Exception:
                pass

    def event_streams(self):
        return [self._stream] if self._stream is not None else []

    def on_event(self, stream, now: float) -> None:
        try:
            data = stream.read()
        except OSError:
            data = b""
        if not data:  # the monitor ended: poll instead
            self._close_stream()
        self.refresh(now)

    def interval(self, now: float):
        return EVENT_INTERVAL if self._stream is not None else FALLBACK_INTERVAL

    # -- reading -----------------------------------------------------------
    def _read(self):
        try:
            entries = sorted(p for p in self.dir.iterdir())
        except OSError:
            return None
        batteries, mains = [], []
        for entry in entries:
            kind = (read_text(entry / "type") or "").lower()
            if (read_text(entry / "scope") or "").lower() == "device":
                continue
            if kind == "battery":
                info = self._battery(entry)
                if info is not None:
                    batteries.append(info)
            elif kind == "mains" or kind.startswith("usb"):
                online = read_int(entry / "online")
                if online is not None:
                    mains.append(online > 0)
        if not batteries:
            return None
        return {
            "onAc": any(mains) if mains else None,
            "batteries": [b[0] for b in batteries],
            "combinedPercent": self._combined(batteries),
        }

    def _battery(self, path: Path):
        """Returns (public dict, now, full) or None; now/full share a unit."""
        for now_name, full_name, rate_name in (
                ("energy_now", "energy_full", "power_now"),
                ("charge_now", "charge_full", "current_now")):
            now, full = read_int(path / now_name), read_int(path / full_name)
            if now is not None and full is not None and full > 0:
                rate = read_int(path / rate_name)
                break
        else:
            now = full = rate = None
        percent = read_int(path / "capacity")
        if percent is None and now is not None:
            percent = now * 100 // full
        if percent is None:
            return None
        percent = max(0, min(100, percent))
        state = STATES.get((read_text(path / "status") or "").lower(), "unknown")
        public = {
            "id": path.name,
            "percent": percent,
            "state": state,
            "minutesRemaining": self._minutes(state, now, full, rate),
        }
        return public, now, full

    @staticmethod
    def _minutes(state, now, full, rate):
        if now is None or full is None or rate is None or rate == 0:
            return None
        rate = abs(rate)
        if state == "discharging":
            hours = now / rate
        elif state == "charging":
            hours = max(full - now, 0) / rate
        else:
            return None
        minutes = int(hours * 60 + 0.5)
        if minutes > MAX_MINUTES:
            return None
        return minutes

    @staticmethod
    def _combined(batteries):
        if not batteries:
            return None
        if all(b[1] is not None and b[2] for b in batteries):
            total_full = sum(b[2] for b in batteries)
            value = 100.0 * sum(b[1] for b in batteries) / total_full
        else:
            value = sum(b[0]["percent"] for b in batteries) / len(batteries)
        return max(0, min(100, int(value + 0.5)))
