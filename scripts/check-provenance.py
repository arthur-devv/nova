#!/usr/bin/env python3
"""G5 provenance check: every tracked file must have a recorded origin.

A file is covered when either
  * docs/provenance/originals.tsv lists its path with its exact SHA-256
    (a reviewed original Nova file or a licensed third-party file), or
  * a provenance record docs/provenance/CR-*.yml lists its path under `files:`
    (content written through the clean-room process or by maintainers after the
    public history began).
Symlinks are hashed by their target string. Exit 1 on any uncovered file,
stale originals entry, or malformed record.

Usage: check-provenance.py [ROOT]   (default: repository root)
"""
import hashlib
import os
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent).resolve()
PROV = ROOT / "docs/provenance"
CLASSES = re.compile(r"^(original|original-edited|third-party:[A-Za-z0-9.+-]+)$")


def tracked():
    try:
        top = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--show-toplevel"],
                             capture_output=True, text=True).stdout.strip()
        if not top or pathlib.Path(top).resolve() != ROOT:
            raise OSError("not a repository root")  # walk the directory instead
        out = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                             capture_output=True, check=True).stdout
        return sorted({p for p in out.decode().split("\0") if p})
    except (OSError, subprocess.CalledProcessError):
        return sorted(str(p.relative_to(ROOT)) for p in ROOT.rglob("*")
                      if (p.is_file() or p.is_symlink()) and ".git" not in p.parts)


def digest(path):
    if path.is_symlink():
        return hashlib.sha256(os.readlink(path).encode()).hexdigest()
    return hashlib.sha256(path.read_bytes()).hexdigest()


def record_files(text):
    """Paths listed under any `files:` key of a simple YAML record, as plain
    items (`- path/x`) or mappings (`- path: path/x`)."""
    files, indent = [], None
    for line in text.splitlines():
        if m := re.match(r"^(\s*)files:\s*$", line):
            indent = len(m.group(1))
            continue
        if indent is None or not line.strip() or line.lstrip().startswith("#"):
            continue
        if len(line) - len(line.lstrip()) <= indent and not line.lstrip().startswith("-"):
            indent = None
            continue
        if m := re.match(r"^\s*-\s+(?:path:\s*)?['\"]?([^'\"#{}:]+?)['\"]?\s*(?:#.*)?$", line):
            files.append(m.group(1))
    return files


def main():
    errors, covered = [], {}
    orig = PROV / "originals.tsv"
    if orig.exists():
        for n, line in enumerate(orig.read_text().splitlines(), 1):
            if not line or line.startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) != 4 or not re.fullmatch(r"[0-9a-f]{64}", cols[1]) or not CLASSES.match(cols[2]) or not cols[3].strip():
                errors.append(f"originals.tsv:{n}: malformed (path, sha256, class, review)")
                continue
            covered.setdefault(cols[0], set()).add(("orig", cols[1]))
    for rec in sorted(PROV.glob("CR-*.yml")):
        text = rec.read_text()
        for key in ("id:", "status:", "spec:"):
            if not re.search(rf"^{key}", text, re.M):
                errors.append(f"{rec.name}: missing `{key[:-1]}`")
        for f in record_files(text):
            covered.setdefault(f, set()).add(("cr", rec.name))
        covered.setdefault(str(rec.relative_to(ROOT)), set()).add(("cr", rec.name))  # a record covers itself
    files = tracked()
    present = set(files)
    for rel in files:
        p = ROOT / rel
        if not (p.is_file() or p.is_symlink()):
            continue
        marks = covered.get(rel, set())
        if any(k == "cr" for k, _ in marks):
            continue
        h = digest(p)
        if ("orig", h) in marks:
            continue
        errors.append(f"uncovered: {rel}" + (" (content differs from originals.tsv)" if marks else ""))
    for rel, marks in covered.items():
        if rel not in present and any(k == "orig" for k, _ in marks):
            errors.append(f"stale originals.tsv entry: {rel}")
    for e in errors:
        print(f"provenance: {e}")
    print(f"provenance: {len(files)} files, {len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
