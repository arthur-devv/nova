#!/usr/bin/env python3
"""Check whether a newer Nova release exists. Never downloads or installs.

Reads the installed version from ~/.config/hypr/VERSION and the update policy
from Nova's settings file (settings v2, section "updates"):

    "source":  ""                      disabled: no network access (default)
                     "github:OWNER/REPO"     GitHub Releases (uses `gh` when signed in,
                                             so private repositories work)
                     "https://…/latest.json" a release manifest: {"version": "3.5.0", …}
                     "file:///…/latest.json" a local manifest (testing, offline mirrors)
    "channel": "stable" | "testing"   (testing also offers pre-releases)

Environment variables NOVA_UPDATE_SOURCE and NOVA_UPDATE_CHANNEL override the
settings. Prints one JSON object:

    {"enabled": bool, "installed": "3.4.0-rc.1", "latest": "3.4.0"|null,
     "update": bool, "source": "...", "error": "..."|null}

Exit status is 0 even when the check fails; failures are reported in "error".
"""
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

HYPR = Path(os.environ.get("AURORA_CONFIG_ROOT", Path.home() / ".config/hypr"))
SEMVER = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$")
TIMEOUT = 8


def parse(version):
    """Return a sortable key following SemVer 2.0 precedence, or None."""
    m = SEMVER.match(version.strip())
    if not m:
        return None
    major, minor, patch, pre = int(m[1]), int(m[2]), int(m[3]), m[4]
    if pre is None:
        return (major, minor, patch, 1, ())
    ids = tuple((0, int(p), "") if p.isdigit() else (1, 0, p) for p in pre.split("."))
    return (major, minor, patch, 0, ids)


def is_prerelease(version):
    key = parse(version)
    return key is not None and key[3] == 0


def setting(name, default):
    """Read updates.<name> from Nova's settings (v2), or return default."""
    sys.path.insert(0, str(Path(__file__).resolve().parents[3] / ".local/lib/nova"))
    try:
        import novasettings
        settings, _ = novasettings.load()
        value = settings.get("updates", {}).get(name)
        return default if value is None else value
    except Exception:
        return default


def fetch_json(url):
    if not url.startswith(("https://", "file://")):
        raise ValueError("update source must use https:// (or file:// for local testing)")
    req = urllib.request.Request(url, headers={"User-Agent": "nova-update-check",
                                               "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        return json.loads(r.read(1_000_000))


def github_releases(repo):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
        raise ValueError("expected github:OWNER/REPO")
    gh = shutil.which("gh")
    if gh:
        r = subprocess.run([gh, "api", f"repos/{repo}/releases?per_page=30"],
                           capture_output=True, text=True, timeout=TIMEOUT)
        if r.returncode == 0:
            return json.loads(r.stdout)
    return fetch_json(f"https://api.github.com/repos/{repo}/releases?per_page=30")


def latest_version(source, channel):
    if source.startswith("github:"):
        candidates = []
        for rel in github_releases(source[7:]):
            if rel.get("draft"):
                continue
            tag = str(rel.get("tag_name", ""))
            if parse(tag) is None:
                continue
            if channel != "prerelease" and (rel.get("prerelease") or is_prerelease(tag)):
                continue
            candidates.append(tag.lstrip("v"))
        return max(candidates, key=parse) if candidates else None
    manifest = fetch_json(source)
    version = str(manifest.get("version", "")).lstrip("v")
    if parse(version) is None:
        raise ValueError("release manifest has no valid version")
    if channel != "prerelease" and is_prerelease(version):
        return None
    return version


def main():
    source = os.environ.get("NOVA_UPDATE_SOURCE", setting("source", "")) or ""
    channel = os.environ.get("NOVA_UPDATE_CHANNEL", setting("channel", "stable"))
    if channel == "testing":
        channel = "prerelease"
    try:
        installed = (HYPR / "VERSION").read_text().strip()
    except OSError:
        installed = ""
    result = {"enabled": bool(source), "installed": installed or None, "latest": None,
              "update": False, "source": source, "error": None}
    if source and parse(installed) is None:
        result["error"] = "installed VERSION is missing or not a valid version"
    elif source:
        try:
            latest = latest_version(source, channel)
            result["latest"] = latest
            result["update"] = bool(latest) and parse(latest) > parse(installed)
        except Exception as e:  # network, auth, JSON: report, never crash the loop
            result["error"] = f"{type(e).__name__}: {e}"[:300]
    print(json.dumps(result))


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        order = ["3.4.0-rc.1", "3.4.0-rc.2", "3.4.0-rc.10", "3.4.0", "3.4.1", "3.10.0"]
        assert sorted(order, key=parse) == order, sorted(order, key=parse)
        assert parse("v3.4.0") == parse("3.4.0") and parse("1.7.6-1x") is not None
        assert parse("not-a-version") is None and is_prerelease("3.4.0-rc.1")
        print("self-test ok")
        sys.exit(0)
    main()
