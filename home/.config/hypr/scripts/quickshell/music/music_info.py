#!/usr/bin/env python3
"""music_info.sh — print {"artUrl": path} with the embedded cover of a local Spotify track."""
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit


def cache_dir():
    value = os.environ.get("XDG_CACHE_HOME", "")
    base = Path(value) if value and os.path.isabs(value) else Path.home() / ".cache"
    return base / "nova" / "media"


def local_track_path():
    result = subprocess.run(
        ["playerctl", "--player=spotify", "metadata", "xesam:url"],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        timeout=3, text=True,
    )
    if result.returncode != 0:
        return None
    parts = urlsplit(result.stdout.strip())
    if parts.scheme != "file" or parts.netloc not in ("", "localhost"):
        return None
    path = unquote(parts.path)
    if "\0" in path or not os.path.isabs(path) or not os.path.isfile(path):
        return None
    return path


def extract_cover(path):
    digest = hashlib.sha256(path.encode("utf-8", "surrogateescape")).hexdigest()
    folder = cache_dir()
    final = folder / f"cover-{digest}.jpg"
    if final.is_file() and final.stat().st_size > 0:
        return str(final)
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    tmp = folder / f"cover-{digest}.tmp{os.getpid()}.jpg"
    try:
        subprocess.run(
            ["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", path,
             "-an", "-frames:v", "1", str(tmp)],
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            timeout=10,
        )
        if tmp.is_file() and tmp.stat().st_size > 0:
            os.replace(tmp, final)
            return str(final)
    finally:
        try:
            tmp.unlink()
        except OSError:
            pass
    return ""


def main():
    art = ""
    try:
        path = local_track_path()
        if path:
            art = extract_cover(path)
    except Exception:  # always answer with valid JSON and exit 0
        art = ""
    print(json.dumps({"artUrl": art}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
