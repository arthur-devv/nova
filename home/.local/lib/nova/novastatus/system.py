"""CPU, memory and temperature (B5). Sampled only while somebody watches."""

from pathlib import Path

from .source import Source
from .util import read_int, read_text

INTERVAL = 3.0
GRACE = 10.0
RESUME_DELAY = 1.0


class SystemSource(Source):
    name = "system"

    def __init__(self, root: Path):
        super().__init__()
        self.root = Path(root)
        self.watchers = 0
        self.last_interest = None  # monotonic time a watcher was last seen
        self._cpu_prev = None
        self._cpu_percent = 0.0
        self._booting = False

    # -- interest tracking -------------------------------------------------
    def add_watcher(self, now: float) -> None:
        resume = not self.sampling(now)
        self.watchers += 1
        self.last_interest = now
        if resume:
            self._resume(now)

    def remove_watcher(self, now: float) -> None:
        self.watchers = max(0, self.watchers - 1)
        self.last_interest = now

    def sampling(self, now: float) -> bool:
        if self.watchers > 0:
            return True
        return self.last_interest is not None and now - self.last_interest < GRACE

    def _resume(self, now: float) -> None:
        """Take a fresh CPU baseline, publish memory/temperature now."""
        try:
            self._cpu_prev = self._cpu_times()
        except Exception:
            self._cpu_prev = None
        self.refresh(now)
        self.next_due = now + RESUME_DELAY

    def start(self, now: float) -> None:
        # One sample at start so the published document has values.
        self._booting = True
        try:
            super().start(now)
        finally:
            self._booting = False

    def refresh(self, now: float) -> None:
        if not (self._booting or self.sampling(now)):
            self.next_due = None  # nobody is looking: do not sample
            return
        super().refresh(now)

    def interval(self, now: float):
        return INTERVAL if self.sampling(now) else None

    # -- reading -----------------------------------------------------------
    def _read(self):
        total_kib, avail_kib = self._meminfo()
        used_kib = max(0, total_kib - avail_kib)
        temp, source = self._temperature()
        return {
            "cpuPercent": self._cpu(),
            "memoryPercent": round(min(100.0, 100.0 * used_kib / total_kib), 1),
            "memoryUsedMiB": used_kib // 1024,
            "memoryTotalMiB": total_kib // 1024,
            "temperatureC": temp,
            "temperatureSource": source,
        }

    def _cpu_times(self):
        text = read_text(self.root / "proc/stat")
        for line in (text or "").splitlines():
            parts = line.split()
            if parts and parts[0] == "cpu":
                values = [int(v) for v in parts[1:9]]
                values += [0] * (8 - len(values))
                return sum(values), values[3] + values[4]  # total, idle+iowait
        raise ValueError("no cpu line in /proc/stat")

    def _cpu(self) -> float:
        current = self._cpu_times()
        previous, self._cpu_prev = self._cpu_prev, current
        base_total, base_idle = previous if previous else (0, 0)
        total = current[0] - base_total
        idle = current[1] - base_idle
        if total > 0:
            self._cpu_percent = round(max(0.0, min(100.0, 100.0 * (total - idle) / total)), 1)
        return self._cpu_percent

    def _meminfo(self):
        found = {}
        for line in (read_text(self.root / "proc/meminfo") or "").splitlines():
            key, _, rest = line.partition(":")
            if key in ("MemTotal", "MemAvailable"):
                found[key] = int(rest.split()[0])
        if found.get("MemTotal", 0) <= 0 or "MemAvailable" not in found:
            raise ValueError("cannot read /proc/meminfo")
        return found["MemTotal"], found["MemAvailable"]

    # -- temperature -------------------------------------------------------
    def _hwmon(self):
        """Yields (chip name, label, degrees C) for every hwmon temperature."""
        base = self.root / "sys/class/hwmon"
        try:
            chips = sorted(base.iterdir())
        except OSError:
            return
        for chip in chips:
            name = read_text(chip / "name") or ""
            try:
                inputs = sorted(chip.glob("temp*_input"))
            except OSError:
                continue
            for path in inputs:
                milli = read_int(path)
                if milli is None:
                    continue
                label = read_text(path.with_name(path.name[:-6] + "_label")) or ""
                yield name, label, milli / 1000.0

    def _temperature(self):
        readings = list(self._hwmon())

        def pick(chip, labels):
            for label in labels:
                for name, lab, value in readings:
                    if name == chip and lab == label:
                        return value, f"{chip}/{label}"
            return None

        for chip, labels in (("k10temp", ("Tctl",)),
                             ("coretemp", ("Package id 0",)),
                             ("zenpower", ("Tdie", "Tctl"))):
            found = pick(chip, labels)
            if found:
                return round(found[0], 1), found[1]
        zenpower = [r for r in readings if r[0] == "zenpower"]
        if zenpower:
            name, label, value = zenpower[0]
            return round(value, 1), f"{name}/{label}" if label else name
        return self._thermal_zone()

    def _thermal_zone(self):
        best = None
        try:
            zones = sorted((self.root / "sys/class/thermal").glob("thermal_zone*"))
        except OSError:
            zones = []
        for zone in zones:
            kind = read_text(zone / "type")
            milli = read_int(zone / "temp")
            if kind in ("x86_pkg_temp", "acpitz") and milli is not None:
                if best is None or milli > best[0]:
                    best = (milli, kind)
        if best is None:
            return None, None
        return round(best[0] / 1000.0, 1), f"thermal/{best[1]}"
