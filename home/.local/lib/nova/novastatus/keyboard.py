"""Active keyboard layout from hyprctl and Hyprland's event socket (B3)."""

import json
import os
import re

from .eventsource import EventSource, Missing
from .util import SocketStream

INTERVAL = 60.0
_TRAILING = re.compile(r"\(([^()]*)\)\s*$")


def short_code(layout: str) -> str:
    """2-3 letter code: trailing parenthesised text, else first two letters."""
    match = _TRAILING.search(layout)
    if match:
        inner = match.group(1).strip()
        if 2 <= len(inner) <= 3 and inner.isalpha():
            return inner.upper()
    letters = [c for c in layout if c.isalpha()]
    return "".join(letters[:2]).upper()


def socket_path_from_env(env=None):
    env = os.environ if env is None else env
    runtime = env.get("XDG_RUNTIME_DIR", "")
    signature = env.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    if not runtime or not signature or "/" in signature or signature in (".", ".."):
        return None
    return os.path.join(runtime, "hypr", signature, ".socket2.sock")


class KeyboardSource(EventSource):
    name = "keyboard"

    def __init__(self, runner, socket_path="env", env=None, opener=SocketStream):
        """socket_path: a path, None (not in Hyprland) or "env" (derive it);
        opener(path) connects to the event socket (replaceable in tests)."""
        super().__init__(runner)
        self.opener = opener
        self.socket_path = socket_path_from_env(env) if socket_path == "env" else socket_path
        self._buffer = b""

    def interval(self, now: float):
        return INTERVAL

    def open_stream(self):
        if self.socket_path is None:
            return None
        self._buffer = b""
        return self.opener(self.socket_path)

    def _read_data(self):
        if self.socket_path is None:
            raise Missing()
        result = self._run(["hyprctl", "devices", "-j"])
        if result.returncode != 0:
            raise Missing()
        keyboards = json.loads(result.stdout).get("keyboards")
        if not isinstance(keyboards, list) or not keyboards:
            raise Missing()
        keyboards = [k for k in keyboards if isinstance(k, dict)]
        chosen = next((k for k in keyboards if k.get("main") is True), keyboards[0])
        layout = str(chosen.get("active_keymap") or "")
        codes = str(chosen.get("layout") or "")
        layouts = [code.strip() for code in codes.split(",") if code.strip()]
        return {"layout": layout, "short": short_code(layout), "layouts": layouts}

    # -- socket2 events ----------------------------------------------------
    def wants_event(self, data: bytes, now: float) -> bool:
        self._buffer += data
        if len(self._buffer) > 65536:
            self._buffer = self._buffer[-4096:]
        *lines, self._buffer = self._buffer.split(b"\n")
        newest = None
        for line in lines:
            text = line.decode("utf-8", "replace")
            if text.startswith("activelayout>>"):
                _keyboard, _, layout = text[len("activelayout>>"):].partition(",")
                newest = layout.strip()
        if newest:
            self._apply_layout(newest)
        return False  # the event itself carries the new value

    def _apply_layout(self, layout: str) -> None:
        fields = dict(self.fields) if self.available else {"layouts": []}
        fields.update(layout=layout, short=short_code(layout))
        before = (self.available, self.fields)
        self.available, self.error, self.fields = True, None, fields
        self._worked = True
        if before != (True, fields):
            for callback in list(self._listeners):
                callback(self)
