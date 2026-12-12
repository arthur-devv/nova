#!/usr/bin/env python3
"""Read Nova's sound state (outputs, microphones, playing apps) through pactl."""
import json
import os
import signal
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

ERROR_MESSAGE = "Sound service unavailable. Reconnecting…"
CALL_TIMEOUT = 1.5  # seconds per pactl call; calls run in parallel so the total stays below 2 s


def _run(args, timeout=CALL_TIMEOUT):
    """Run pactl with an argument list; return stdout text or None on any failure."""
    try:
        proc = subprocess.Popen(
            ["pactl", *args],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
            text=True,
        )
    except (OSError, ValueError):
        return None
    try:
        out, _ = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            proc.kill()
        # Do not wait for grandchildren that may still hold the pipe.
        try:
            proc.communicate(timeout=0.2)
        except Exception:
            pass
        return None
    except Exception:
        return None
    return out if proc.returncode == 0 else None


def _json_list(text):
    if text is None:
        return None
    try:
        value = json.loads(text)
    except ValueError:
        return None
    return value if isinstance(value, list) else None


def _average_volume(item):
    values = item.get("volume")
    if not isinstance(values, dict) or not values:
        return 0
    percents = []
    for channel in values.values():
        if not isinstance(channel, dict):
            continue
        text = str(channel.get("value_percent", "")).strip().rstrip("%")
        try:
            percents.append(float(text))
            continue
        except ValueError:
            pass
        raw = channel.get("value")
        if isinstance(raw, (int, float)):
            percents.append(raw * 100.0 / 65536.0)
    if not percents:
        return 0
    return max(0, min(150, int(sum(percents) / len(percents) + 0.5)))


def _props(item):
    props = item.get("properties")
    return props if isinstance(props, dict) else {}


def _port_names(item):
    active = item.get("active_port")
    if isinstance(active, str) and active:
        return [active.lower()]
    ports = item.get("ports")
    names = []
    if isinstance(ports, list):
        for port in ports:
            if isinstance(port, dict):
                names.append(str(port.get("name", "")).lower())
    return names


def _sink_icon(item):
    props = _props(item)
    form = str(props.get("device.form_factor", "")).lower()
    ports = _port_names(item)
    if form in ("headphone", "headset", "hands-free", "handsfree") or any(
        "headphone" in p or "headset" in p for p in ports
    ):
        return "audio-headphones"
    name = str(item.get("name", "")).lower()
    if (
        "hdmi" in name
        or "displayport" in name
        or any("hdmi" in p or "displayport" in p or "display-port" in p for p in ports)
        or "hdmi" in str(props.get("device.profile.name", "")).lower()
    ):
        return "video-display"
    return "audio-speakers"


def _is_monitor(item):
    props = _props(item)
    return (
        str(item.get("name", "")).endswith(".monitor")
        or str(props.get("device.class", "")) == "monitor"
        or item.get("monitor_of_sink") not in (None, "", 4294967295)
    )


def _device(item, default_name, icon):
    name = str(item.get("name", ""))
    return {
        "id": int(item.get("index", 0)),
        "name": name,
        "description": str(item.get("description", "")),
        "volume": _average_volume(item),
        "mute": bool(item.get("mute", False)),
        "is_default": bool(name) and name == default_name,
        "icon": icon,
    }


def _app(item):
    props = _props(item)
    app = str(props.get("application.name") or props.get("application.process.binary") or "")
    media = str(props.get("media.name") or "")
    return {
        "id": int(item.get("index", 0)),
        "name": media or app,
        "app": app,
        "description": app or media,
        "icon": str(props.get("application.icon_name") or ""),
        "volume": _average_volume(item),
        "mute": bool(item.get("mute", False)),
        "sink": int(item.get("sink", -1)) if str(item.get("sink", "")).lstrip("-").isdigit() else -1,
    }


def _error():
    return {"error": ERROR_MESSAGE, "outputs": [], "inputs": [], "apps": []}


def get_data():
    calls = [
        ["--format=json", "list", "sinks"],
        ["--format=json", "list", "sources"],
        ["--format=json", "list", "sink-inputs"],
        ["get-default-sink"],
        ["get-default-source"],
    ]
    with ThreadPoolExecutor(max_workers=len(calls)) as pool:
        results = list(pool.map(_run, calls))
    sinks, sources, streams = (_json_list(r) for r in results[:3])
    if sinks is None or sources is None or streams is None:
        return _error()
    default_sink = (results[3] or "").strip()
    default_source = (results[4] or "").strip()
    try:
        outputs = [_device(i, default_sink, _sink_icon(i)) for i in sinks if isinstance(i, dict)]
        inputs = [
            _device(i, default_source, "audio-input-microphone")
            for i in sources
            if isinstance(i, dict) and not _is_monitor(i)
        ]
        apps = [_app(i) for i in streams if isinstance(i, dict)]
    except (TypeError, ValueError):
        return _error()
    for devices in (outputs, inputs):
        devices.sort(key=lambda d: (not d["is_default"], d["description"].casefold()))
    apps.sort(key=lambda a: (a["description"].casefold(), a["id"]))
    return {"outputs": outputs, "inputs": inputs, "apps": apps}


if __name__ == "__main__":
    print(json.dumps(get_data()))
    sys.exit(0)
