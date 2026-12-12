#!/usr/bin/env python3
"""Nova Bluetooth panel back end: --status, --connect, --pair-connect, --disconnect."""
import json
import os
import re
import subprocess
import sys

MAC_RE = re.compile(r"^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$")
CTRL_RE = re.compile("[\u0000-\u001f\u007f-\u009f]")
ICONS = {
    "audio-headset": "\U000f02cb", "audio-headphones": "\U000f02cb",
    "input-keyboard": "\U000f030c", "input-mouse": "\U000f037d",
    "input-gaming": "\U000f02b4", "phone": "\U000f03f2",
    "audio-card": "\U000f04c3",
}


class Unavailable(Exception):
    pass


def timeout_s(default):
    try:
        v = float(os.environ.get("NOVA_NET_TIMEOUT", ""))
        if v > 0:
            return v
    except ValueError:
        pass
    return default


def run(args, default_timeout=4.0):
    """Return (rc, stdout). Raise Unavailable if missing or timed out."""
    env = dict(os.environ, LC_ALL="C")
    try:
        p = subprocess.run(["bluetoothctl"] + args, env=env, stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           timeout=timeout_s(default_timeout), check=False)
    except (OSError, subprocess.SubprocessError):
        raise Unavailable()
    return p.returncode, p.stdout.decode("utf-8", "replace")


def clean(s):
    return CTRL_RE.sub("", s)


def fields(text):
    out = {}
    for line in text.splitlines():
        if ":" in line and line[:1] in (" ", "\t"):
            k, _, v = line.strip().partition(":")
            out.setdefault(k.strip(), v.strip())
    return out


def mac_norm(m):
    return m.upper()


def is_unnamed(name, mac):
    n = name.strip().upper()
    return n == "" or n == mac or n == mac.replace(":", "-")


def device_info(mac):
    rc, out = run(["info", mac])
    if rc != 0 or not out.strip():
        return None
    f = fields(out)
    if "Name" not in f and "Alias" not in f and "Paired" not in f:
        return None
    return f


def status():
    empty = {"present": False, "power": "off", "connected": [], "devices": []}
    rc, out = run(["show"])
    if rc != 0 or "No default controller" in out or "Controller" not in out:
        return empty
    ctrl = fields(out)
    powered = ctrl.get("Powered", "").lower() == "yes"
    rc, out = run(["devices"])
    listed = {}
    if rc == 0:
        for line in out.splitlines():
            parts = line.split(None, 2)
            if len(parts) >= 2 and parts[0] == "Device" and MAC_RE.match(parts[1]):
                listed[mac_norm(parts[1])] = parts[2] if len(parts) > 2 else ""
    connected, paired, unpaired = [], [], []
    for mac, lname in listed.items():
        f = device_info(mac)
        if f is None:
            f = {"Name": lname}
        is_paired = f.get("Paired", "no").lower() == "yes"
        is_conn = f.get("Connected", "no").lower() == "yes"
        if not powered and not is_paired:
            continue
        name = clean(f.get("Alias") or f.get("Name") or lname).strip()
        unnamed = is_unnamed(name, mac)
        if unnamed and not (is_paired or is_conn):
            continue
        dev = {"id": mac, "mac": mac, "name": mac if unnamed else name,
               "action": "Connect" if is_paired else "Pair"}
        m = re.search(r"\((\d+)\)", f.get("Battery Percentage", ""))
        if m and 0 <= int(m.group(1)) <= 100:
            dev["battery"] = int(m.group(1))
        icon = ICONS.get(f.get("Icon", ""))
        if icon:
            dev["icon"] = icon
        if powered and is_conn:
            connected.append(dev)
        elif is_paired:
            paired.append(dev)
        else:
            unpaired.append(dev)
    key = lambda d: (d["name"].lower(), d["mac"])
    return {"present": True, "power": "on" if powered else "off",
            "connected": sorted(connected, key=key),
            "devices": sorted(paired, key=key) + sorted(unpaired, key=key)}


class Fail(Exception):
    pass


def step(args, limit=20.0):
    try:
        return run(args, limit)
    except Unavailable:
        raise Fail("Bluetooth is not available or timed out")


def state(mac, key):
    f = device_info(mac)
    if f is None:
        raise Fail("Device not known; scan first")
    return f.get(key, "").lower() == "yes"


def act(kind, mac):
    mac = mac_norm(mac)
    if kind == "connect":
        if not state(mac, "Connected"):
            step(["connect", mac])
        if not state(mac, "Connected"):
            raise Fail("Could not connect")
    elif kind == "pair":
        if not state(mac, "Paired"):
            step(["pair", mac])
            if not state(mac, "Paired"):
                raise Fail("Pairing failed")
        step(["trust", mac], 4.0)
        step(["connect", mac])
        if not state(mac, "Connected"):
            raise Fail("Could not connect")
    else:
        step(["disconnect", mac])
        if state(mac, "Connected"):
            raise Fail("Could not disconnect")


def main(argv):
    flags = {"--connect": "connect", "--pair-connect": "pair", "--disconnect": "disconnect"}
    if argv == ["--status"]:
        try:
            result = status()
        except Unavailable:
            result = {"error": "Bluetooth is not available"}
        print(json.dumps(result, ensure_ascii=False))
        return 0
    if len(argv) == 2 and argv[0] in flags and MAC_RE.match(argv[1]):
        try:
            act(flags[argv[0]], argv[1])
        except Fail as e:
            print(str(e), file=sys.stderr)
            return 1
        except Unavailable:
            print("Bluetooth is not available", file=sys.stderr)
            return 1
        return 0
    print("usage: bluetooth_state.py --status | --connect MAC | --pair-connect MAC | --disconnect MAC",
          file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
