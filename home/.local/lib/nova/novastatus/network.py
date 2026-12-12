"""Network connection through NetworkManager's nmcli (B1)."""

import re

from .eventsource import EventSource, Missing

DEBOUNCE = 0.5
FULL_INTERVAL = 60.0
WIFI_INTERVAL = 15.0
VPN_TYPES = ("vpn", "wireguard")
KINDS = {"802-11-wireless": "wifi", "wifi": "wifi", "802-3-ethernet": "ethernet",
         "ethernet": "ethernet", "vpn": "vpn", "wireguard": "vpn"}
IGNORED_TYPES = ("loopback",)
_DEVICE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.@-]{0,31}$")


def split_terse(line: str):
    """Split an `nmcli -t` line on unescaped colons and drop the escapes."""
    fields, current, escaped = [], [], False
    for char in line:
        if escaped:
            current.append(char)
            escaped = False
        elif char == "\\":
            escaped = True
        elif char == ":":
            fields.append("".join(current))
            current = []
        else:
            current.append(char)
    fields.append("".join(current))
    return fields


def _rows(text: str, width: int):
    for line in text.splitlines():
        if not line.strip():
            continue
        fields = split_terse(line)
        if len(fields) >= width:
            yield fields


def _signal(text):
    try:
        return max(0, min(100, int(text.strip())))
    except ValueError:
        return None


class NetworkSource(EventSource):
    name = "network"
    debounce = DEBOUNCE

    def __init__(self, runner):
        super().__init__(runner)
        self._on_wifi = False

    def open_stream(self):
        return self.runner.stream(["nmcli", "monitor"])

    def interval(self, now: float):
        return WIFI_INTERVAL if self._on_wifi else FULL_INTERVAL

    # -- reading -----------------------------------------------------------
    def _nmcli(self, *args):
        result = self._run(["nmcli", "-t", *args])
        if result.returncode != 0:
            raise Missing()  # NetworkManager is not running
        return result.stdout

    def _read_data(self):
        general = self._nmcli("-f", "STATE", "general", "status")
        rows = list(_rows(general, 1))
        if not rows:
            raise Missing()
        state = self._map_state(rows[0][0])  # raises Missing for unknown text
        wifi_on, airplane = self._radios()
        kind, name, signal = None, None, None
        if state != "disconnected" or not airplane:
            kind, name, signal = self._connection(state)
        self._on_wifi = state == "connected" and signal is not None
        return {"state": state, "kind": kind, "name": name, "signal": signal,
                "wifiEnabled": wifi_on, "airplane": airplane}

    @staticmethod
    def _map_state(text: str) -> str:
        text = text.strip().lower()
        if text.startswith("connected"):
            return "connected"
        if text.startswith("connecting"):
            return "connecting"
        if text.startswith(("disconnected", "disconnecting", "asleep")):
            return "disconnected"
        raise Missing()  # e.g. "NetworkManager is not running."

    def _radios(self):
        rows = list(_rows(self._nmcli("-f", "WIFI,WWAN", "radio", "all"), 2))
        if not rows:
            return False, False
        wifi, wwan = (value.strip().lower() for value in rows[0][:2])
        return wifi == "enabled", wifi == "disabled" and wwan == "disabled"

    def _connection(self, state: str):
        text = self._nmcli("-f", "NAME,TYPE,DEVICE,STATE,DEFAULT,DEFAULT6,VPN",
                           "connection", "show", "--active")
        wanted = "activating" if state == "connecting" else "activated"
        active = []
        for f in _rows(text, 6):
            if f[1].strip() in IGNORED_TYPES:
                continue
            row = {"name": f[0], "type": f[1].strip(), "device": f[2].strip(),
                   "state": f[3].strip(), "default": "yes" in (f[4].strip(), f[5].strip()),
                   "vpn": f[1].strip() in VPN_TYPES or (len(f) > 6 and f[6].strip() == "yes")}
            active.append(row)
        pool = [r for r in active if r["state"] == wanted]
        if not pool and state == "connecting":
            pool = [r for r in active if r["state"] != "activated"]
        plain = [r for r in pool if not r["vpn"]]
        has_vpn = any(r["vpn"] for r in pool)
        primary = next((r for r in plain if r["default"]), None)
        if primary is None and (has_vpn or state == "connecting"):
            primary = plain[0] if plain else None
        if primary is None:
            if has_vpn:  # VPN without a visible underlying connection
                return "vpn", None, None
            return None, None, None
        kind = "vpn" if has_vpn else KINDS.get(primary["type"], "other")
        name, signal = primary["name"] or None, None
        if KINDS.get(primary["type"]) == "wifi":
            ssid, signal = self._wifi_details(primary["device"])
            name = ssid or name
        return kind, name, signal

    def _wifi_details(self, device: str):
        if not _DEVICE.match(device):
            return None, None
        try:
            text = self._nmcli("-f", "IN-USE,SSID,SIGNAL", "device", "wifi", "list",
                               "ifname", device, "--rescan", "no")
        except Missing:
            return None, None
        for fields in _rows(text, 3):
            if fields[0].strip() == "*":
                return fields[1] or None, _signal(fields[2])
        return None, None

    # -- requests ----------------------------------------------------------
    def set_wifi(self, value, now: float):
        if not isinstance(value, bool):
            return False, "invalid wifi value"
        try:
            result = self._run(["nmcli", "radio", "wifi", "on" if value else "off"])
        except Exception:
            return False, "nmcli failed"
        ok = result.returncode == 0
        self.refresh(now)
        return (True, None) if ok else (False, "nmcli failed")
