#!/usr/bin/env python3
"""Nova desktop-entry indexer (CR-017 B1-B3).

Prints one JSON array of launchable applications to stdout. Standard library
only. Exec lines are only rewritten here, never run.
"""
import json
import os
import sys

DESKTOP = "Hyprland"
FIELD_CODES = set("fFuUdDnNvm")
UNESCAPES = {"s": " ", "n": "\n", "t": "\t", "r": "\r", "\\": "\\"}


def env_path(name, default):
    value = os.environ.get(name, "")
    return value if value.startswith("/") else default


def application_dirs(environ=None):
    home = os.path.expanduser("~")
    data_home = env_path("XDG_DATA_HOME", os.path.join(home, ".local/share"))
    data_dirs = os.environ.get("XDG_DATA_DIRS", "") or "/usr/local/share:/usr/share"
    bases = [data_home] + [d for d in data_dirs.split(":") if d]
    dirs = [os.path.join(b, "applications") for b in bases]
    dirs += [os.path.join(home, ".local/share/flatpak/exports/share/applications"),
             "/var/lib/flatpak/exports/share/applications"]
    seen, result = set(), []
    for d in dirs:
        key = os.path.normpath(d)
        if key not in seen:
            seen.add(key)
            result.append(key)
    return result


def locale_candidates():
    value = os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    modifier = ""
    if "@" in value:
        value, modifier = value.split("@", 1)
    value = value.split(".")[0]
    if not value or value in ("C", "POSIX"):
        return []
    lang, _, country = value.partition("_")
    out = []
    if country and modifier:
        out.append(f"{lang}_{country}@{modifier}")
    if country:
        out.append(f"{lang}_{country}")
    if modifier:
        out.append(f"{lang}@{modifier}")
    out.append(lang)
    return out


def unescape(value):
    if "\\" not in value:
        return value
    out, i = [], 0
    while i < len(value):
        ch = value[i]
        if ch == "\\" and i + 1 < len(value) and value[i + 1] in UNESCAPES:
            out.append(UNESCAPES[value[i + 1]])
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def split_list(raw):
    items, cur, i = [], [], 0
    while i < len(raw):
        ch = raw[i]
        if ch == "\\" and i + 1 < len(raw) and raw[i + 1] == ";":
            cur.append(";")
            i += 2
        elif ch == ";":
            items.append("".join(cur))
            cur = []
            i += 1
        else:
            cur.append(ch)
            i += 1
    if cur:
        items.append("".join(cur))
    return [unescape(x).strip() for x in items if x.strip()]


def parse_entry(text):
    """Return the key/value map of the [Desktop Entry] group, or None."""
    entry, inside, found = {}, False, False
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("["):
            if not line.endswith("]"):
                return None
            inside = line == "[Desktop Entry]"
            found = found or inside
            continue
        if not inside:
            continue
        key, sep, value = line.partition("=")
        if not sep:
            return None
        entry.setdefault(key.strip(), value.strip())
    return entry if found else None


def localized(entry, key, candidates):
    for cand in candidates:
        value = entry.get(f"{key}[{cand}]")
        if value:
            return value
    return entry.get(key, "")


def is_true(value):
    return value == "true"


def find_program(name, path_dirs):
    if not name:
        return False
    if "/" in name:
        return os.path.isfile(name) and os.access(name, os.X_OK)
    for d in path_dirs:
        candidate = os.path.join(d, name)
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return True
    return False


def convert_exec(raw, name, icon, path):
    out, i = [], 0
    while i < len(raw):
        ch = raw[i]
        if ch != "%" or i + 1 >= len(raw):
            out.append(ch)
            i += 1
            continue
        code = raw[i + 1]
        i += 2
        if code == "%":
            out.append("%")
        elif code == "i":
            if icon:
                out.append("--icon " + icon)
        elif code == "c":
            out.append(name)
        elif code == "k":
            out.append(path)
        # %f %F %u %U ... and unknown codes are dropped
    return "".join(out).strip()


def build_item(entry, app_id, path, candidates, desktops, path_dirs):
    if entry.get("Type") != "Application" or "Exec" not in entry:
        return None
    if is_true(entry.get("NoDisplay")) or is_true(entry.get("Hidden")):
        return None
    only = split_list(entry.get("OnlyShowIn", ""))
    if only and not desktops.intersection(only):
        return None
    if desktops.intersection(split_list(entry.get("NotShowIn", ""))):
        return None
    try_exec = unescape(entry.get("TryExec", ""))
    if try_exec and not find_program(try_exec, path_dirs):
        return None
    name = unescape(localized(entry, "Name", candidates))
    if not name:
        return None
    icon = unescape(entry.get("Icon", ""))
    return {
        "name": name,
        "appId": app_id,
        "exec": convert_exec(unescape(entry["Exec"]), name, icon, path),
        "icon": icon,
        "comment": unescape(localized(entry, "Comment", candidates)),
        "genericName": unescape(localized(entry, "GenericName", candidates)),
        "keywords": split_list(localized(entry, "Keywords", candidates)),
        "categories": split_list(entry.get("Categories", "")),
        "terminal": is_true(entry.get("Terminal")),
        "path": path,
    }


def collect():
    candidates = locale_candidates()
    desktops = set(d for d in os.environ.get("XDG_CURRENT_DESKTOP", DESKTOP).split(":") if d)
    path_dirs = [d for d in os.environ.get("PATH", "").split(":") if d]
    seen, items = set(), []
    for base in application_dirs():
        for root, dirs, files in os.walk(base):
            dirs.sort()
            for fname in sorted(files):
                if not fname.endswith(".desktop"):
                    continue
                path = os.path.join(root, fname)
                rel = os.path.relpath(path, base)
                app_id = rel.replace(os.sep, "-")
                if app_id in seen:
                    continue
                try:
                    with open(path, encoding="utf-8") as handle:
                        entry = parse_entry(handle.read())
                except (OSError, UnicodeError):
                    continue
                if entry is None:
                    continue
                seen.add(app_id)  # a hidden user entry still masks system ones
                item = build_item(entry, app_id, path, candidates, desktops, path_dirs)
                if item:
                    items.append(item)
    items.sort(key=lambda it: (it["name"].casefold(), it["appId"]))
    return items


def main():
    try:
        items = collect()
    except Exception:  # unreadable trees must not break the shell
        items = []
    try:
        sys.stdout.write(json.dumps(items, ensure_ascii=False))
        sys.stdout.write("\n")
        sys.stdout.flush()
    except (OSError, ValueError, AttributeError, UnicodeError):
        return 1
    return 0


if __name__ == "__main__":
    code = main()
    try:
        sys.stdout.flush()
    except Exception:
        code = 1
    sys.stderr.flush()
    os._exit(code)  # skip the interpreter's own flush, which fails on a closed pipe
