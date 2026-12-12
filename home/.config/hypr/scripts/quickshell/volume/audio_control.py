#!/usr/bin/env python3
"""audio_control.sh ACTION TYPE TARGET [VALUE] — change volume, mute or default device."""
import json
import re
import subprocess
import sys

NAME_RE = re.compile(r"^[A-Za-z0-9._:@-]{1,200}$")
INDEX_RE = re.compile(r"^[0-9]{1,9}$")
VOLUME_RE = re.compile(r"^[0-9]{1,3}$")
ACTIONS = ("set-volume", "toggle-mute", "set-mute", "set-default")
TYPES = ("sink", "source", "sink-input")
UNAVAILABLE = "That device is no longer available."


class Invalid(Exception):
    pass


def _pactl(args, capture=False):
    result = subprocess.run(
        ["pactl", *args],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE if capture else subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=5,
        text=True,
    )
    if result.returncode != 0:
        raise OSError("pactl failed")
    return result.stdout


def parse(argv):
    if len(argv) < 3 or len(argv) > 4:
        raise Invalid("Usage: audio_control.sh ACTION TYPE TARGET [VALUE]")
    action, kind, target = argv[0], argv[1], argv[2]
    value = argv[3] if len(argv) == 4 else ""
    if action not in ACTIONS:
        raise Invalid("Unknown action.")
    if kind not in TYPES:
        raise Invalid("Unknown device type.")
    if kind == "sink-input":
        if not INDEX_RE.match(target):
            raise Invalid("Invalid stream index.")
    elif not NAME_RE.match(target):
        raise Invalid("Invalid device name.")
    if action == "set-default" and kind == "sink-input":
        raise Invalid("Only outputs and microphones can be the default.")
    if action == "set-volume":
        if not VOLUME_RE.match(value) or int(value) > 150:
            raise Invalid("Volume must be a whole number from 0 to 150.")
    elif action == "set-mute" and value not in ("0", "1"):
        raise Invalid("Mute value must be 0 or 1.")
    return action, kind, target, value


def _move_streams(sink_name):
    try:
        streams = json.loads(_pactl(["--format=json", "list", "sink-inputs"], capture=True))
    except (OSError, ValueError, subprocess.SubprocessError):
        return
    if not isinstance(streams, list):
        return
    for stream in streams:
        index = str(stream.get("index", "")) if isinstance(stream, dict) else ""
        if INDEX_RE.match(index):
            try:
                _pactl(["move-sink-input", index, sink_name])
            except (OSError, subprocess.SubprocessError):
                pass  # a stream may have ended meanwhile


def run(action, kind, target, value):
    if action == "set-volume":
        _pactl([f"set-{kind}-volume", target, f"{int(value)}%"])
    elif action == "toggle-mute":
        _pactl([f"set-{kind}-mute", target, "toggle"])
    elif action == "set-mute":
        _pactl([f"set-{kind}-mute", target, value])
    else:
        _pactl([f"set-default-{kind}", target])
        if kind == "sink":
            _move_streams(target)


def main(argv):
    try:
        parsed = parse(argv)
    except Invalid as exc:
        print(json.dumps({"error": str(exc)}))
        return 2
    try:
        run(*parsed)
    except (OSError, subprocess.SubprocessError):
        print(json.dumps({"error": UNAVAILABLE}))
        return 1
    print(json.dumps({"ok": True}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
