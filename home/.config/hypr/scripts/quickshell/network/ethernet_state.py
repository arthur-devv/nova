#!/usr/bin/env python3
"""Nova Ethernet panel back end: prints the wired connection state as JSON."""
import json
import os
import re
import subprocess
import sys

CTRL_RE = re.compile("[\u0000-\u001f\u007f-\u009f]")


class Unavailable(Exception):
    pass


def run(args):
    try:
        t = float(os.environ.get("NOVA_NET_TIMEOUT", ""))
        if t <= 0:
            t = 4.0
    except ValueError:
        t = 4.0
    try:
        p = subprocess.run(["nmcli"] + args, env=dict(os.environ, LC_ALL="C"),
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, timeout=t, check=False)
    except (OSError, subprocess.SubprocessError):
        raise Unavailable()
    if p.returncode != 0:
        raise Unavailable()
    return p.stdout.decode("utf-8", "replace")


def split_terse(line):
    """Split an nmcli terse line on unescaped colons."""
    parts, cur, i = [], "", 0
    while i < len(line):
        c = line[i]
        if c == "\\" and i + 1 < len(line):
            cur += line[i + 1]
            i += 2
            continue
        if c == ":":
            parts.append(cur)
            cur = ""
        else:
            cur += c
        i += 1
    parts.append(cur)
    return parts


def map_state(s):
    s = s.strip().lower()
    if s.startswith("connected"):
        return "connected"
    if "connecting" in s:
        return "connecting"
    if s == "unavailable":
        return "unavailable"
    return "disconnected"


def clean(s):
    return CTRL_RE.sub("", s)


def carrier(dev):
    root = os.environ.get("NOVA_SYSFS_NET") or "/sys/class/net"
    if not dev or "/" in dev or dev in (".", ".."):
        return None
    try:
        with open(os.path.join(root, dev, "carrier"), encoding="ascii") as f:
            v = f.read(8).strip()
    except (OSError, ValueError):
        return None
    return True if v == "1" else False if v == "0" else None


def ipv4(dev):
    try:
        out = run(["-t", "-f", "IP4.ADDRESS", "device", "show", dev])
    except Unavailable:
        return "No IP"
    for line in out.splitlines():
        k, _, v = line.partition(":")
        if k.startswith("IP4.ADDRESS") and v.strip():
            return clean(v.strip().split("/")[0]) or "No IP"
    return "No IP"


def status():
    out = run(["-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"])
    cands = []
    for line in out.splitlines():
        p = split_terse(line)
        if len(p) < 4 or p[1] != "ethernet" or p[2].strip().lower().startswith("unmanaged"):
            continue
        cands.append((clean(p[0]), map_state(p[2]), clean(p[3])))
    if not cands:
        return {"present": False, "device": None, "connected": None,
                "connectionState": "unavailable", "carrier": None}
    chosen = next((c for want in ("connected", "connecting") for c in cands if c[1] == want), cands[0])
    dev, st, name = chosen
    conn = None
    if st == "connected":
        conn = {"id": dev, "device": dev,
                "name": name if name and name != "--" else "Wired connection",
                "ip": ipv4(dev)}
    return {"present": True, "device": dev, "connected": conn,
            "connectionState": st, "carrier": carrier(dev)}


def main(argv):
    if argv:
        print("usage: ethernet_state.py", file=sys.stderr)
        return 2
    try:
        result = status()
    except Unavailable:
        result = {"error": "NetworkManager is not available"}
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
