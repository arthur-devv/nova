"""Nova Search's private, rebuildable file catalogue. No query history."""
import fcntl
import math
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import time
import zipfile
from xml.etree import ElementTree

CACHE = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "nova/search"
DB = CACHE / "files-v1.sqlite"
FOLDERS = ("Documents", "Desktop", "Downloads", "Pictures", "Music", "Videos")
TEXT_TYPES = {".txt", ".md", ".markdown", ".pdf", ".docx", ".odt"}
MAX_TEXT = 256 * 1024


def file_roots():
    return [p for name in FOLDERS if (p := Path.home() / name).is_dir() and not p.is_symlink()]


def allowed(path):
    if not any(path.is_relative_to(root) for root in file_roots()):
        return False
    return (not any(part.startswith(".") for part in path.relative_to(Path.home()).parts)
            and path.resolve(strict=True) == path and (path.is_file() or path.is_dir()))


def extract(path):
    """Limit work per document. Only visible files in Documents and Desktop qualify."""
    ext = path.suffix.lower()
    if ext == ".pdf":
        result = subprocess.run(["pdftotext", "-l", "32", "-enc", "UTF-8", str(path), "-"],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=3, check=True)
        return result.stdout[:MAX_TEXT].decode(errors="ignore")
    if ext in (".odt", ".docx"):
        with zipfile.ZipFile(path) as archive:
            member = archive.getinfo("content.xml" if ext == ".odt" else "word/document.xml")
            if member.file_size > 4 * 1024 * 1024:
                return ""
            xml = archive.read(member)
            if b"<!DOCTYPE" in xml:
                return ""
            return " ".join(ElementTree.fromstring(xml).itertext())[:MAX_TEXT]
    with path.open("rb") as stream:
        return stream.read(MAX_TEXT).decode(errors="ignore")


def paths(roots):
    excluded = {"node_modules", "build", "target", "__pycache__"}
    if not roots:
        return
    if shutil.which("fd"):
        cmd = ["fd", "-0", "--color", "never", "-t", "f", "-t", "d", "--max-depth", "10"]
        for name in excluded:
            cmd.extend(["-E", name])
        data = subprocess.check_output([*cmd, ".", *roots], timeout=30)
        for raw in data.split(b"\0"):
            if raw:
                yield raw
        return
    for root in roots:
        for folder, dirs, files in os.walk(root):
            parent = Path(folder)
            dirs[:] = [d for d in dirs if not d.startswith(".") and d not in excluded and not (parent/d).is_symlink()]
            for name in dirs + files:
                path = parent / name
                if not name.startswith(".") and not path.is_symlink() and (name in dirs or path.is_file()):
                    yield os.fsencode(path) + (b"/" if name in dirs else b"")
            if len(parent.relative_to(root).parts) >= 9:
                dirs.clear()


def refresh(force=False):
    CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (CACHE / "refresh.lock").open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return {"status": "busy"}
        marker = CACHE / "complete"
        if not force and DB.exists() and marker.exists() and time.time() - marker.stat().st_mtime < 60:
            return {"status": "fresh"}
        os.nice(10)
        roots = file_roots()
        if not DB.exists():
            DB.touch(mode=0o600)
        with sqlite3.connect(DB) as db:
            db.execute("PRAGMA journal_mode=WAL")
            db.execute("CREATE TABLE IF NOT EXISTS files(path TEXT UNIQUE, name TEXT, mtime INTEGER, folder INTEGER)")
            # Searchable terms only. The original document bodies are never copied into a column.
            db.execute("CREATE VIRTUAL TABLE IF NOT EXISTS words USING fts5(body, content='', contentless_delete=1)")
            previous = {p: (i, t) for i, p, t in db.execute("SELECT rowid,path,mtime FROM files")}
            for raw in paths(roots):
                try:
                    path = Path(raw.decode())
                    stamp = path.stat().st_mtime_ns
                except (OSError, UnicodeError):
                    continue
                old = previous.pop(str(path), None)
                if old and old[1] == stamp:
                    continue
                if old:
                    db.execute("DELETE FROM words WHERE rowid=?", (old[0],))
                    db.execute("DELETE FROM files WHERE rowid=?", (old[0],))
                folder = raw.endswith(b"/")
                cur = db.execute("INSERT INTO files VALUES (?,?,?,?)",
                                 (str(path), path.name.casefold(), stamp, folder))
                if folder or path.suffix.lower() not in TEXT_TYPES or path.relative_to(Path.home()).parts[0] not in FOLDERS[:2]:
                    continue
                try:
                    if allowed(path) and path.stat().st_size <= 20 * 1024 * 1024:
                        text = extract(path)
                        if text:
                            db.execute("INSERT INTO words(rowid,body) VALUES (?,?)", (cur.lastrowid, text))
                except (OSError, subprocess.SubprocessError, zipfile.BadZipFile, ElementTree.ParseError,
                        KeyError, RuntimeError, ValueError):
                    continue
            db.executemany("DELETE FROM words WHERE rowid=?", [(i,) for i, _ in previous.values()])
            db.executemany("DELETE FROM files WHERE rowid=?", [(i,) for i, _ in previous.values()])
            total = db.execute("SELECT count(*) FROM files").fetchone()[0]
        marker.touch()
        return {"status": "ready", "entries": total}


def result(path, score, kind):
    label = str(path.parent.relative_to(Path.home()))
    icon = "folder" if kind == "Folder" else {".pdf": "application-pdf", ".png": "image-x-generic",
            ".jpg": "image-x-generic", ".mp3": "audio-x-generic"}.get(path.suffix.lower(), "text-x-generic")
    return dict(name=path.name, appId="aurora-file-" + str(path), exec="aurora-file:" + str(path),
                sectionLabel="Files", score=score, subtitle=f"{kind} · ~/{label}", icon=icon)


def lookup(query, mode):
    terms = query.casefold().split()[:8]
    recent = mode == "Recent"
    if not recent and (not terms or len(query) < 2):
        return []
    results = {}
    with sqlite3.connect(DB.as_uri() + "?mode=ro", uri=True, timeout=0.2) as db:
        if mode != "Contents":
            where = " AND ".join((["folder=0"] if recent else []) + ["instr(name, ?) > 0"] * len(terms))
            order = "mtime DESC" if recent else "name = ? DESC, instr(name, ?) = 1 DESC, mtime DESC"
            args = terms if recent else terms + [query.casefold(), terms[0]]
            for raw, folder in db.execute(f"SELECT path,folder FROM files WHERE {where} ORDER BY {order} LIMIT 32", args):
                path = Path(raw)
                if path.exists() and allowed(path):
                    results[raw] = result(path, 40 + len(results), "Folder" if folder else "File")
                if len(results) == 12:
                    break
        tokens = re.findall(r"\w+", query, re.UNICODE)[:8]
        if mode in ("All", "Contents") and tokens and len(query) >= 3 and len(results) < 12:
            match = " AND ".join('"' + t + '"*' for t in tokens)
            sql = """SELECT files.path FROM words JOIN files ON files.rowid=words.rowid
                     WHERE words MATCH ? ORDER BY rank LIMIT 24"""
            for (raw,) in db.execute(sql, (match,)):
                if raw not in results and Path(raw).is_file() and allowed(Path(raw)):
                    results[raw] = result(Path(raw), 100 + len(results), "Contents")
                if len(results) == 12:
                    break
    return list(results.values())


UNITS = [
    {"mm": .001, "cm": .01, "m": 1, "km": 1000, "in": .0254, "ft": .3048, "yd": .9144, "mi": 1609.344},
    {"mg": .001, "g": 1, "kg": 1000, "oz": 28.349523125, "lb": 453.59237, "lbs": 453.59237},
    {"s": 1, "min": 60, "h": 3600, "days": 86400},
    {"ml": 1, "l": 1000}, {"mph": 1.609344, "km/h": 1, "kph": 1},
    {"b": 1, "kb": 1000, "mb": 10**6, "gb": 10**9, "tb": 10**12,
     "kib": 1024, "mib": 1024**2, "gib": 1024**3, "tib": 1024**4},
]


def convert(query):
    match = re.fullmatch(r"([+-]?(?:\d+\.?\d*|\.\d+))\s*°?([a-z/]+)\s+(?:to|in)\s+°?([a-z/]+)", query.lower())
    if not match:
        return None
    amount, source, target = match.groups()
    value = float(amount)
    if source in ("c", "f", "k") and target in ("c", "f", "k"):
        c = {"c": value, "f": (value - 32) / 1.8, "k": value - 273.15}[source]
        value = {"c": c, "f": c * 1.8 + 32, "k": c + 273.15}[target]
    else:
        group = next((g for g in UNITS if source in g and target in g), None)
        if not group:
            return None
        value = value * group[source] / group[target]
    return format(value, ".10g") if math.isfinite(value) else None
