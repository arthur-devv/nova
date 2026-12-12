"""Volume and mute through WirePlumber's wpctl (B4, B5)."""

import re
from decimal import ROUND_HALF_UP, Decimal

from .eventsource import EventSource, Missing, SourceError

DEBOUNCE = 0.05
POLL_INTERVAL = 2.0
SAFETY_INTERVAL = 30.0  # re-read while the pactl stream is up
SINK = "@DEFAULT_AUDIO_SINK@"
SOURCE = "@DEFAULT_AUDIO_SOURCE@"
TARGETS = {"sink": SINK, "source": SOURCE}
MAX_PERCENT = 150
_VOLUME = re.compile(r"^Volume:\s*(\d+(?:\.\d+)?|\.\d+)(\s+\[MUTED\])?\s*$")
_DESCRIPTION = re.compile(r'^\s*\*?\s*node\.description\s*=\s*"(.*)"\s*$')
_EVENT = re.compile(rb"on (sink|source|server)(?: #\d+)?\s*$")


def parse_volume(text: str):
    """(percent, muted) from `wpctl get-volume`; raises SourceError."""
    for line in text.splitlines():
        match = _VOLUME.match(line.strip())
        if match:
            percent = (Decimal(match.group(1)) * 100).quantize(Decimal(1), ROUND_HALF_UP)
            return max(0, min(MAX_PERCENT, int(percent))), match.group(2) is not None
    raise SourceError("unexpected output")


class AudioSource(EventSource):
    name = "audio"
    debounce = DEBOUNCE

    def __init__(self, runner):
        super().__init__(runner)
        self._baseline = None  # (volume, muted, micMuted) of the previous read
        self._change = None
        self._seq = 0
        self._tail = b""

    def open_stream(self):
        self._tail = b""
        return self.runner.stream(["pactl", "subscribe"])

    def interval(self, now: float):
        return SAFETY_INTERVAL if self.stream_up else POLL_INTERVAL

    def wants_event(self, data: bytes, now: float) -> bool:
        self._tail += data
        *lines, self._tail = self._tail.split(b"\n")
        self._tail = self._tail[-512:]
        return any(_EVENT.search(line.strip()) for line in lines)

    # -- reading -----------------------------------------------------------
    def _wpctl(self, *args):
        return self._run(["wpctl", *args])

    def _read_data(self):
        sink = self._wpctl("get-volume", SINK)
        if sink.returncode != 0:
            raise Missing()
        volume, muted = parse_volume(sink.stdout)
        mic_volume, mic_muted = None, None
        source = self._wpctl("get-volume", SOURCE)
        if source.returncode == 0:
            mic_volume, mic_muted = parse_volume(source.stdout)
        self._track_change(volume, muted, mic_muted)
        return {"volume": volume, "muted": muted, "micVolume": mic_volume,
                "micMuted": mic_muted, "sinkName": self._sink_name(), "change": self._change}

    def _sink_name(self):
        result = self._wpctl("inspect", SINK)
        if result.returncode != 0:
            return None
        for line in result.stdout.splitlines():
            match = _DESCRIPTION.match(line)
            if match:
                return match.group(1)
        return None

    def _track_change(self, volume, muted, mic_muted) -> None:
        current = (volume, muted, mic_muted)
        previous, self._baseline = self._baseline, current
        if previous is None or previous == current:
            return
        if volume != previous[0]:
            kind = "volume"
        elif muted != previous[1]:
            kind = "mute"
        elif mic_muted != previous[2] and mic_muted is not None and previous[2] is not None:
            kind = "mic-mute"
        else:
            return
        self._seq += 1
        self._change = {"kind": kind, "seq": self._seq}

    # -- requests ----------------------------------------------------------
    def _request(self, argv, now: float):
        try:
            result = self._run(argv)
        except Exception:
            return False, "wpctl failed"
        self.refresh(now)
        return (True, None) if result.returncode == 0 else (False, "wpctl failed")

    def set_volume(self, target, now: float, *, percent=None, step=None):
        """Exactly one of percent (0-150) or step (-100..100), already validated."""
        if target not in TARGETS:
            return False, "invalid target"
        if percent is not None:
            amount = f"{percent}%"
        else:
            amount = f"{abs(step)}%{'+' if step >= 0 else '-'}"
        return self._request(["wpctl", "set-volume", "-l", "1.5", TARGETS[target], amount], now)

    def set_mute(self, target, value, now: float):
        if target not in TARGETS:
            return False, "invalid target"
        word = "toggle" if value == "toggle" else ("1" if value is True else "0")
        return self._request(["wpctl", "set-mute", TARGETS[target], word], now)
