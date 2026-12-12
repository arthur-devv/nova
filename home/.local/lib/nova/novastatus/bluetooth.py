"""Bluetooth state through BlueZ's bluetoothctl (B2)."""

import re
import subprocess

from .eventsource import EventSource, Missing

INTERVAL = 10.0
MAX_DEVICES = 8
_MAC = re.compile(r"^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$")
_DEVICE_LINE = re.compile(r"^Device\s+(\S+)\s*(.*)$")


def parse_info(text: str) -> dict:
    """Interesting fields of `bluetoothctl info`."""
    out = {"alias": None, "name": None, "icon": None, "battery": None}
    for line in text.splitlines():
        key, _, value = line.strip().partition(":")
        value = value.strip()
        if key == "Alias":
            out["alias"] = value or None
        elif key == "Name":
            out["name"] = value or None
        elif key == "Icon":
            out["icon"] = value or None
        elif key == "Battery Percentage":
            match = re.search(r"\((\d+)\)", value) or re.match(r"^(\d+)$", value)
            if match:
                out["battery"] = max(0, min(100, int(match.group(1))))
            else:
                hex_match = re.match(r"^0x([0-9a-fA-F]+)$", value)
                if hex_match:
                    out["battery"] = max(0, min(100, int(hex_match.group(1), 16)))
    return out


class BluetoothSource(EventSource):
    name = "bluetooth"

    def __init__(self, runner):
        super().__init__(runner)

    def interval(self, now: float):
        return INTERVAL

    def _ctl(self, *args):
        return self._run(["bluetoothctl", *args], timeout=3.0)

    def _read_data(self):
        show = self._ctl("show")
        powered = None
        for line in show.stdout.splitlines():
            key, _, value = line.strip().partition(":")
            if key == "Powered":
                powered = value.strip() == "yes"
        if powered is None:  # "No default controller available"
            raise Missing()
        if not powered:
            return {"powered": False, "connected": 0, "devices": []}
        listing = self._ctl("devices", "Connected").stdout
        found = []
        for line in listing.splitlines():
            match = _DEVICE_LINE.match(line.strip())
            if match and _MAC.match(match.group(1)):
                found.append((match.group(1), match.group(2).strip()))
        devices = []
        asking = True
        for mac, listed_name in found[:MAX_DEVICES]:
            info = {"alias": None, "name": None, "icon": None, "battery": None}
            if asking:
                try:
                    result = self._ctl("info", mac)
                    if result.returncode == 0:
                        info = parse_info(result.stdout)
                except subprocess.TimeoutExpired:
                    asking = False  # a hung bluetoothctl: do not wait again
                except Missing:
                    asking = False
            devices.append({"name": listed_name or info["alias"] or info["name"] or "",
                            "kind": info["icon"], "battery": info["battery"]})
        return {"powered": True, "connected": len(found), "devices": devices}

    def set_power(self, value, now: float):
        if not isinstance(value, bool):
            return False, "invalid bluetooth value"
        try:
            result = self._ctl("power", "on" if value else "off")
        except Exception:
            return False, "bluetoothctl failed"
        ok = result.returncode == 0
        self.refresh(now)
        return (True, None) if ok else (False, "bluetoothctl failed")
