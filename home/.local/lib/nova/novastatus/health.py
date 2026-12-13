"""Health summary for the bar, read from the last nova-health report.

The checks themselves are slow and run elsewhere (nova-health, CR-110); this
source only reads the small report file they leave behind.
"""

import json
from pathlib import Path

from .source import Source

INTERVAL = 60.0
LEVELS = ("ok", "info", "warn", "critical")


def report_path() -> Path:
    import novapaths  # Nova Paths (CR-001)
    return novapaths.state("health") / "report.json"


class HealthSource(Source):
    name = "health"

    def __init__(self, path=None):
        super().__init__()
        self.path = path

    def interval(self, now: float):
        return INTERVAL

    def _read(self):
        path = self.path or report_path()
        try:
            data = json.loads(Path(path).read_text(encoding="utf-8"))
        except FileNotFoundError:
            return None
        if not isinstance(data, dict):
            raise ValueError("health report is not an object")
        overall = data.get("overall")
        if overall not in LEVELS:
            overall = "ok"
        issues = [i for i in data.get("issues") or [] if isinstance(i, dict)]
        top = next((i for i in issues if i.get("level") == overall), None)
        return {
            "overall": overall,
            "count": sum(1 for i in issues if i.get("level") in ("warn", "critical")),
            "headline": str(top.get("title", ""))[:120] if top and overall in ("warn", "critical") else "",
            "generated": data.get("generated") if isinstance(data.get("generated"), (int, float)) else None,
        }
