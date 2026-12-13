"""Nova Health: plain-language checks of the computer, and safe fixes.

Checks (all read-only, no root):
  disks     space on each real file system
  space     what uses space that can be reclaimed (package cache, app caches,
            logs, Trash, unused packages)
  services  failed system and user services
  restart   a newer kernel was installed than the one running
  drives    drive health that udisks2 reports (NVMe warnings, ATA SMART)
  updates   packages waiting (pacman, AUR through yay, Flatpak); network, so
            cached and refreshed at most every UPDATE_TTL seconds

Every finding is an "issue" with a level (info, warn, critical), a title and a
detail written for people, and the actions that fix it. Actions that need root
go through pkexec, so the polkit agent asks for the password.

Commands live in main(); see `nova-health --help`.
"""

import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

UPDATE_TTL = 3 * 3600
DISK_WARN, DISK_CRITICAL = 85.0, 95.0
CRITICAL_FREE = 5 * 1024 ** 3
MIN_SPACE_ITEM = 50 * 1000 ** 2  # smaller savings are not worth a row
REAL_FS = {"ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "zfs", "bcachefs", "jfs", "reiserfs"}
LEVELS = {"ok": 0, "info": 1, "warn": 2, "critical": 3}
UNIT_RE = re.compile(r"^[A-Za-z0-9@._:\\-]{1,200}\.(service|socket|timer|mount|path|target|scope)$")
PKG_RE = re.compile(r"^[a-z0-9@._+-]+$")


# ---------------------------------------------------------------- utilities

class Runner:
    """Runs commands; tests replace it. Never raises: returns (code, out, err)."""

    def run(self, argv, timeout=30, env=None):
        try:
            p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout,
                               env=env, stdin=subprocess.DEVNULL)
            return p.returncode, p.stdout, p.stderr
        except FileNotFoundError:
            return 127, "", f"{argv[0]}: not installed"
        except subprocess.TimeoutExpired:
            return 124, "", f"{argv[0]}: timed out"
        except OSError as exc:
            return 126, "", str(exc)

    def which(self, name):
        return shutil.which(name)


def human(n):
    n = float(n)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1000 or unit == "TB":
            return f"{n:.0f} {unit}" if unit in ("B", "KB") or n >= 100 else f"{n:.1f} {unit}"
        n /= 1000
    return f"{n:.1f} TB"


def state_dir():
    try:
        import novapaths
        return Path(novapaths.state("health"))
    except Exception:
        base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
        p = Path(base) / "nova" / "health"
        p.mkdir(parents=True, exist_ok=True)
        return p


def write_json(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=1, sort_keys=True), encoding="utf-8")
    os.replace(tmp, path)


def read_json(path, default=None):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def issue(iid, level, title, detail, actions=(), area=""):
    return {"id": iid, "level": level, "title": title, "detail": detail,
            "actions": list(actions), "area": area}


def action(aid, label, args=(), confirm="", root=False):
    return {"id": aid, "label": label, "args": list(args), "confirm": confirm, "root": root}


# ---------------------------------------------------------------- checks

def check_disks(mounts_text=None, statvfs=os.statvfs):
    """Real file systems from /proc/self/mounts, one entry per device."""
    if mounts_text is None:
        try:
            mounts_text = Path("/proc/self/mounts").read_text()
        except OSError:
            return []
    seen, disks = set(), []
    for line in mounts_text.splitlines():
        parts = line.split()
        if len(parts) < 3 or parts[2] not in REAL_FS or parts[0] in seen:
            continue
        mount = parts[1].replace("\\040", " ")
        if mount.startswith(("/boot", "/snap", "/var/lib/docker")):
            continue
        try:
            st = statvfs(mount)
        except OSError:
            continue
        total = st.f_blocks * st.f_frsize
        if total < 1024 ** 3:
            continue
        seen.add(parts[0])
        free = st.f_bavail * st.f_frsize
        used = total - st.f_bfree * st.f_frsize
        percent = round(100.0 * used / max(1, used + free), 1)
        disks.append({"mount": mount, "device": parts[0], "total": total, "free": free,
                      "used": used, "percent": percent})
    return disks


def disk_issues(disks, has_cleanup=False):
    out = []
    for d in disks:
        name = "Your main drive" if d["mount"] == "/" else f"The drive at {d['mount']}"
        if d["percent"] >= DISK_CRITICAL or d["free"] < CRITICAL_FREE:
            level = "critical"
            detail = (f"Only {human(d['free'])} is free. Apps can fail to save files and updates "
                      "can fail. Free some space now.")
        elif d["percent"] >= DISK_WARN:
            level = "warn"
            detail = f"{human(d['free'])} free of {human(d['total'])}."
        else:
            continue
        out.append(issue(f"disk:{d['mount']}", level, f"{name} is {d['percent']:.0f}% full", detail,
                         [action("open-space", "Review cleanup options")] if has_cleanup else [], "space"))
    return out


def dir_size(runner, path, timeout=60):
    if not os.path.isdir(path):
        return 0
    code, out, _ = runner.run(["du", "-sb", "--", str(path)], timeout=timeout)
    try:
        return int(out.split()[0])
    except (IndexError, ValueError):
        return 0


# Keep the newest copy of installed packages and no copies of uninstalled ones.
PACKAGE_CACHE_RULES = ("-k1", "-uk0")


def package_cache_savings(runner):
    if not runner.which("paccache"):
        return 0
    candidates = set()
    for rule in PACKAGE_CACHE_RULES:
        # -vv lists absolute paths, unlike the translated summary. Both passes
        # can select the same old versions of an uninstalled package.
        code, out, _ = runner.run(["/usr/bin/paccache", "-dvv", rule], timeout=60)
        if code == 0:
            candidates.update(line for line in out.splitlines() if os.path.isabs(line))
    total = 0
    for path in candidates:
        try:
            total += os.lstat(path).st_size
        except OSError:
            continue  # The cache may change during a scan.
    return total


def check_space(runner, home=None):
    """Reclaimable space, largest first. Each entry has a clean action."""
    home = Path(home or os.path.expanduser("~"))
    xdg_cache = Path(os.environ.get("XDG_CACHE_HOME") or home / ".cache")
    xdg_data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local" / "share")
    items = []

    pkg = package_cache_savings(runner)
    if pkg:
        items.append({"id": "pkg-cache", "name": "Downloaded package files",
                      "detail": "Removes older versions and downloads for uninstalled packages.",
                      "bytes": pkg, "action": action("clean-pkg-cache", "Clean", root=True)})

    caches = [xdg_cache / "thumbnails", xdg_cache / "yay", xdg_cache / "pip", xdg_cache / "go-build",
              home / ".npm" / "_cacache", xdg_cache / "pnpm", xdg_cache / "yarn"]
    cache_bytes = sum(dir_size(runner, p) for p in caches)
    if cache_bytes:
        items.append({"id": "user-cache", "name": "App download and thumbnail caches",
                      "detail": "Thumbnails and package-manager downloads. They are made again when needed.",
                      "bytes": cache_bytes, "action": action("clean-user-cache", "Clean")})

    code, out, _ = runner.run(["journalctl", "--disk-usage"], timeout=20)
    m = re.search(r"take up ([0-9.]+)([KMGT])", out or "")
    if m:
        journal = int(float(m.group(1)) * {"K": 1e3, "M": 1e6, "G": 1e9, "T": 1e12}[m.group(2)])
        if journal > 300e6:
            items.append({"id": "journal", "name": "System logs",
                          "detail": "Old log messages. The last 200 MB are kept.",
                          "bytes": journal, "action": action("vacuum-journal", "Trim", root=True)})

    trash = dir_size(runner, xdg_data / "Trash")
    if trash:
        items.append({"id": "trash", "name": "Trash", "detail": "Files you deleted.",
                      "bytes": trash, "action": action("empty-trash", "Empty",
                                                       confirm="Empty the Trash? The files cannot be brought back.")})

    code, out, _ = runner.run(["pacman", "-Qdtq"], timeout=20)
    orphans = [p for p in out.split() if PKG_RE.match(p)] if code == 0 else []
    if orphans:
        code, info, _ = runner.run(["pacman", "-Qi", *orphans], timeout=30)
        size = 0
        for m in re.finditer(r"Installed Size\s*:\s*([0-9.]+)\s*([KMG]?i?B)", info or ""):
            size += float(m.group(1)) * {"B": 1, "KiB": 1024, "MiB": 1024 ** 2, "GiB": 1024 ** 3}.get(m.group(2), 1)
        names = ", ".join(orphans[:8]) + (f" and {len(orphans) - 8} more" if len(orphans) > 8 else "")
        items.append({"id": "orphans", "name": f"{len(orphans)} unused packages",
                      "detail": f"Installed as helpers for apps that are gone: {names}.",
                      "bytes": int(size), "packages": orphans,
                      "action": action("remove-orphans", "Remove", root=True,
                                       confirm=f"Remove {len(orphans)} packages nothing needs any more?")})

    items = [i for i in items if i["bytes"] >= MIN_SPACE_ITEM]
    items.sort(key=lambda i: -i["bytes"])
    return items


def check_services(runner):
    found = []
    for scope, flag in (("system", []), ("user", ["--user"])):
        code, out, _ = runner.run(["systemctl", *flag, "--failed", "--plain", "--no-legend", "--no-pager"], timeout=15)
        if code not in (0, 1):
            continue
        for line in out.splitlines():
            unit = line.split()[0] if line.split() else ""
            if UNIT_RE.match(unit):
                found.append({"unit": unit, "scope": scope})
    return found


def service_issues(services):
    out = []
    for s in services:
        user = s["scope"] == "user"
        name = re.sub(r"\.(service|socket|timer|mount|path|target|scope)$", "", s["unit"])
        args = [s["unit"], "--user"] if user else [s["unit"]]
        out.append(issue(f"service:{s['scope']}:{s['unit']}", "warn",
                         f"A background service stopped working: {name}",
                         "It failed and did not start again. Its log usually says why; restarting it often helps.",
                         [action("service-log", "Show log", args),
                          action("restart-service", "Restart", args, root=not user)], "services"))
    return out


def check_restart(runner, modules_root="/usr/lib/modules"):
    code, release, _ = runner.run(["uname", "-r"], timeout=5)
    release = release.strip()
    if code != 0 or not release:
        return {"needed": False}
    if not os.path.isdir(os.path.join(modules_root, release)):
        return {"needed": True, "running": release}
    return {"needed": False, "running": release}


def check_drives(runner):
    """Health that udisks2 publishes over D-Bus (no root needed)."""
    if not runner.which("busctl"):
        return []
    code, out, _ = runner.run(["busctl", "--system", "--json=short", "tree", "org.freedesktop.UDisks2"], timeout=10)
    paths = sorted(set(re.findall(r'"(/org/freedesktop/UDisks2/drives/[^"]+)"', out or "")))
    if not paths:
        code, out, _ = runner.run(["busctl", "--system", "--list", "tree", "org.freedesktop.UDisks2"], timeout=10)
        paths = sorted(set(re.findall(r"(/org/freedesktop/UDisks2/drives/\S+)", out or "")))
    drives = []
    for path in paths:
        def prop(iface, name):
            c, o, _ = runner.run(["busctl", "--system", "--json=short", "get-property",
                                  "org.freedesktop.UDisks2", path, iface, name], timeout=10)
            try:
                return json.loads(o)["data"] if c == 0 else None
            except (ValueError, KeyError, TypeError):
                return None
        model = prop("org.freedesktop.UDisks2.Drive", "Model") or path.rsplit("/", 1)[-1]
        warning = prop("org.freedesktop.UDisks2.NVMe.Controller", "SmartCriticalWarning")
        failing = prop("org.freedesktop.UDisks2.Drive.Ata", "SmartFailing")
        temp = prop("org.freedesktop.UDisks2.NVMe.Controller", "SmartTemperature") \
            or prop("org.freedesktop.UDisks2.Drive.Ata", "SmartTemperature")
        hours = prop("org.freedesktop.UDisks2.NVMe.Controller", "SmartPowerOnHours")
        if warning is None and failing is None:
            continue
        problems = list(warning or []) + (["failing"] if failing else [])
        drives.append({"model": model, "path": path, "problems": problems,
                       "temperatureC": round(temp - 273.15) if isinstance(temp, (int, float)) and temp > 200 else None,
                       "powerOnHours": hours})
    return drives


def drive_issues(drives):
    words = {"spare": "spare space is running out", "temperature": "it is too hot",
             "degraded": "its reliability is degraded", "readonly": "it switched to read-only",
             "volatile_memory": "its memory backup failed", "pmr_readonly": "part of it is read-only",
             "failing": "it reports it is failing"}
    out = []
    for d in drives:
        if d["problems"]:
            why = "; ".join(words.get(p, p) for p in d["problems"])
            out.append(issue(f"drive:{d['path']}", "critical", f"Drive problem: {d['model']}",
                             f"The drive warns that {why}. Back up your files now and plan to replace it.",
                             [], "drives"))
    return out


def check_updates(runner, cache_path, refresh=False, now=None):
    """Pending updates, cached. refresh=True asks the network now."""
    now = now or time.time()
    cached = read_json(cache_path) or {}
    if not refresh and "checked" in cached and cached["checked"] > now - UPDATE_TTL:
        return cached
    result = {"checked": now, "pacman": [], "aur": [], "flatpak": [], "errors": []}
    if runner.which("checkupdates"):
        code, out, err = runner.run(["checkupdates", "--nocolor"], timeout=180)
        if code == 0:
            result["pacman"] = parse_updates(out)
        elif code != 2:  # 2: no updates
            result["errors"].append("Arch packages: " + (err.strip().splitlines() or ["check failed"])[-1])
    if runner.which("yay"):
        code, out, err = runner.run(["yay", "-Qua", "--color", "never"], timeout=120)
        if code in (0, 1):
            result["aur"] = parse_updates(out)
    if runner.which("flatpak"):
        code, out, err = runner.run(["flatpak", "remote-ls", "--updates", "--columns=application,version,branch"], timeout=120)
        if code == 0:
            for line in out.splitlines():
                cols = [c.strip() for c in line.split("\t")] + ["", ""]
                if cols[0]:
                    # Runtimes often have no version; their branch tells them apart.
                    result["flatpak"].append({"name": cols[0], "old": "", "new": cols[1] or cols[2]})
    try:
        write_json(Path(cache_path), result)
    except OSError:
        pass
    return result


def parse_updates(text):
    out = []
    for line in (text or "").splitlines():
        m = re.match(r"^(\S+)\s+(\S+)\s+->\s+(\S+)", line.strip())
        if m and PKG_RE.match(m.group(1)):
            out.append({"name": m.group(1), "old": m.group(2), "new": m.group(3)})
    return out


def update_issues(updates, now=None):
    now = now or time.time()
    n = len(updates.get("pacman", [])) + len(updates.get("aur", [])) + len(updates.get("flatpak", []))
    if not n:
        return []
    kernel = any(u["name"].startswith("linux") and re.match(r"^linux(-lts|-zen|-hardened)?$", u["name"])
                 for u in updates.get("pacman", []))
    level = "warn" if n >= 50 or kernel else "info"
    detail = f"{n} updates are ready." + (" They include a new kernel." if kernel else "") + \
             " Updates fix security problems and bugs."
    return [issue("updates", level, f"{n} software updates are waiting", detail,
                  [action("open-updates", "Review updates")], "updates")]


# ---------------------------------------------------------------- report

def gather(runner=None, refresh_updates=False, with_space=True):
    runner = runner or Runner()
    sd = state_dir()
    disks = check_disks()
    services = check_services(runner)
    restart = check_restart(runner)
    drives = check_drives(runner)
    updates = check_updates(runner, sd / "updates.json", refresh=refresh_updates)
    space = check_space(runner) if with_space else []
    issues = (disk_issues(disks, has_cleanup=bool(space)) + drive_issues(drives)
              + service_issues(services) + update_issues(updates))
    if restart.get("needed"):
        issues.append(issue("restart", "warn", "Restart to finish updating",
                            "A new kernel was installed. Until you restart, some devices (USB drives, "
                            "new hardware) may not work.", [action("restart-now", "Restart now",
                                                                   confirm="Restart the computer now? Save your work first.")],
                            "updates"))
    issues.sort(key=lambda i: -LEVELS[i["level"]])
    worst = max([LEVELS[i["level"]] for i in issues] or [0])
    report = {"generated": time.time(), "overall": [k for k, v in LEVELS.items() if v == worst][0],
              "issues": issues, "disks": disks, "services": services, "restart": restart,
              "drives": drives, "updates": updates}
    if with_space:
        report["space"] = space
    try:
        write_json(sd / "report.json", report)
    except OSError:
        pass
    return report


# ---------------------------------------------------------------- actions

def root_cmd(argv):
    return ["pkexec", *argv]


def do_action(aid, args, runner=None, home=None):
    """Run one fix. Returns {"ok": bool, "message": str, "output": str}."""
    runner = runner or Runner()
    home = Path(home or os.path.expanduser("~"))
    xdg_cache = Path(os.environ.get("XDG_CACHE_HOME") or home / ".cache")
    xdg_data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local" / "share")

    def result(code, out, err, done):
        ok = code == 0
        # pkexec exits 126 when the password prompt is dismissed.
        msg = done if ok else ("Cancelled." if code == 126 else
                               "It did not work: " + ((err or out).strip().splitlines() or ["unknown error"])[-1])
        return {"ok": ok, "message": msg, "output": (out + err)[-4000:]}

    if aid == "clean-pkg-cache":
        output = ""
        for rule in PACKAGE_CACHE_RULES:
            code, out, err = runner.run(root_cmd(["/usr/bin/paccache", "-r", rule]), timeout=600)
            if code:
                return result(code, output + out, err, "")
            output += out + err
        return result(0, output, "", "Old package files removed.")
    if aid == "clean-user-cache":
        for p in [xdg_cache / "thumbnails", xdg_cache / "yay", xdg_cache / "pip", xdg_cache / "go-build",
                  home / ".npm" / "_cacache", xdg_cache / "pnpm", xdg_cache / "yarn"]:
            shutil.rmtree(p, ignore_errors=True)
        return {"ok": True, "message": "Caches cleared.", "output": ""}
    if aid == "vacuum-journal":
        return result(*runner.run(root_cmd(["/usr/bin/journalctl", "--vacuum-size=200M"]), timeout=300),
                      "Old logs removed.")
    if aid == "empty-trash":
        trash = xdg_data / "Trash"
        for sub in ("files", "info", "expunged"):
            shutil.rmtree(trash / sub, ignore_errors=True)
            (trash / sub).mkdir(parents=True, exist_ok=True)
        return {"ok": True, "message": "Trash emptied.", "output": ""}
    if aid == "remove-orphans":
        code, out, _ = runner.run(["pacman", "-Qdtq"], timeout=20)
        pkgs = [p for p in out.split() if PKG_RE.match(p)]
        if not pkgs:
            return {"ok": True, "message": "Nothing to remove.", "output": ""}
        return result(*runner.run(root_cmd(["/usr/bin/pacman", "-Rns", "--noconfirm", *pkgs]), timeout=600),
                      f"Removed {len(pkgs)} unused packages.")
    if aid == "clean-flatpak":
        return result(*runner.run(["flatpak", "uninstall", "--unused", "-y", "--noninteractive"], timeout=600),
                      "Unused Flatpak parts removed.")
    if aid in ("service-log", "restart-service"):
        if not args or not UNIT_RE.match(args[0]):
            return {"ok": False, "message": "Not a service name.", "output": ""}
        user = "--user" in args[1:]
        if aid == "service-log":
            c, o, e = runner.run(["journalctl", *(["--user"] if user else []), "-u", args[0], "-n", "30",
                                  "--no-pager", "-o", "short"], timeout=20)
            return {"ok": c == 0, "message": "", "output": (o or e)[-4000:]}
        argv = ["systemctl", "--user", "restart", args[0]] if user else root_cmd(["/usr/bin/systemctl", "restart", args[0]])
        return result(*runner.run(argv, timeout=60), "Service restarted.")
    if aid == "restart-now":
        return result(*runner.run(["systemctl", "reboot"], timeout=30), "Restarting…")
    return {"ok": False, "message": f"Unknown action {aid!r}.", "output": ""}


# ---------------------------------------------------------------- notifications

def notify(report, runner=None, now=None):
    """Tell the person about new or worse problems once; returns what was sent."""
    runner = runner or Runner()
    now = now or time.time()
    path = state_dir() / "notified.json"
    seen = read_json(path, {}) or {}
    sent, keep = [], {}
    for i in report["issues"]:
        key, lvl = i["id"], LEVELS[i["level"]]
        prev = seen.get(key)
        keep[key] = prev or {"level": lvl, "at": now}
        # updates: remind at most once a day; everything else when new or worse
        repeat = i["id"] == "updates" and prev and now - prev["at"] > 86400 and lvl >= LEVELS["warn"]
        if prev and prev["level"] >= lvl and not repeat:
            continue
        if i["level"] == "info":
            keep[key] = {"level": lvl, "at": now}
            continue
        runner.run(["notify-send", "-a", "Nova", "-i", "dialog-warning" if lvl < 3 else "dialog-error",
                    "-u", "critical" if lvl >= 3 else "normal", i["title"], i["detail"]], timeout=10)
        keep[key] = {"level": lvl, "at": now}
        sent.append(key)
    try:
        write_json(path, keep)
    except OSError:
        pass
    return sent


# ---------------------------------------------------------------- update run

def update_lock(sd=None):
    """An open, exclusively locked file while an update runs, else None."""
    sd = sd or state_dir()
    sd.mkdir(parents=True, exist_ok=True)
    f = open(sd / "update.lock", "w")
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        f.close()
        return None
    return f


def update_running(sd=None):
    lock = update_lock(sd)
    if lock is None:
        return True
    lock.close()
    return False


def terminal_lines(argv):
    """Give pacman terminal output for its progress bars. Input stays disabled."""
    import errno
    import io
    import termios

    master, slave = os.openpty()
    with os.fdopen(master, "rb", buffering=0) as raw:
        try:
            termios.tcsetwinsize(slave, (30, 120))
            process = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=slave,
                                       stderr=subprocess.STDOUT, env={**os.environ, "LC_ALL": "C"})
        finally:
            os.close(slave)
        with io.TextIOWrapper(raw, encoding="utf-8", errors="replace") as stream:
            try:
                for line in stream:
                    line = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", line).strip()
                    if line:
                        yield line
            except OSError as exc:
                if exc.errno != errno.EIO:  # Linux PTY closes with EIO
                    raise
        return process.wait()


def stream_pacman(argv, out):
    lines = terminal_lines(argv)
    aggregate = False
    last = 0
    while True:
        try:
            line = next(lines)
        except StopIteration as end:
            return end.value
        except FileNotFoundError:
            print(argv[0] + ": not installed", file=out)
            return 127
        # Keep the aggregate instead of interleaving parallel file transfers.
        bar = re.match(r"(.+?)\s+\[.*\]\s+(\d+)%$", line)
        if bar:
            label, pct = bar.groups()
            if label.startswith("Total ("):
                aggregate = True
            elif aggregate and "/s " in label:
                continue
            now = time.monotonic()
            if now - last < .25 and pct != "100":
                continue
            last = now
            line = " ".join(label.split()) + " " + pct + "%"
        print(line, file=out, flush=True)


def update_progress(lines):
    info = {"stage": "Preparing system update", "percent": -1}
    total = ""
    for row in lines:
        line = row.strip()
        if line.startswith("Total Download Size:"):
            total = line.split(":", 1)[1].strip()
        elif re.search(r"Synchroni[sz]ing package databases", line):
            info = {"stage": "Refreshing repositories"}
        elif "Retrieving packages" in line:
            info = {"stage": "Downloading packages", "total": total}
        elif line.startswith("$ flatpak "):
            info = {"stage": "Updating Flatpak apps"}
        elif "post-transaction hooks" in line.lower():
            info = {"stage": "Finishing system changes", "detail": "System packages installed"}
        elif info["stage"] == "Finishing system changes" and (step := re.match(r"\(\s*(\d+)/(\d+)\) (.+)", line)):
            current, count, action = step.groups()
            info.update(detail=f"{current} of {count} · {action}",
                        percent=100 * (int(current) - 1) // max(1, int(count)))
        elif "processing package changes" in line.lower() or line.startswith(("upgrading ", "installing ", "reinstalling ")):
            info = {"stage": "Installing packages"}
        elif re.match(r"^(checking |loading package|looking for conflicting)", line):
            info = {"stage": line.rstrip(".").capitalize()}
        elif match := re.fullmatch(r"(.+?) ([\d.]+ \w*B) ([\d.]+ \w*B/s) (\S+) (\d+)%", line):
            name, amount, rate, eta, pct = match.groups()
            if info["stage"] == "Refreshing repositories":
                continue
            group = re.fullmatch(r"Total \((\d+)/(\d+)\)", name)
            info = {"stage": "Downloading packages" if group else "Downloading package",
                    "percent": int(pct), "amount": amount, "rate": rate,
                    "eta": eta if eta not in ("--:--", "00:00") else "",
                    "total": total if group else "",
                    "detail": f"{group[1]} of {group[2]} packages" if group else name}
        elif match := re.fullmatch(r"\(\s*(\d+)/(\d+)\) (.+) (\d+)%", line):
            index, count, action, pct = match.groups()
            if action.startswith(("upgrading ", "installing ", "removing ", "reinstalling ")):
                info = {"stage": "Installing packages", "detail": f"{index} of {count} · {action}",
                        "percent": max(0, (int(index) - 1) * 100 + int(pct)) // max(1, int(count))}
            else:
                info = {"stage": action.capitalize(), "percent": int(pct)}
    # Older jobs only emit milestones. Keep the completed download visible
    # while pacman verifies files, without implying the install is finished.
    if total and "percent" not in info and info["stage"].startswith(("Checking ", "Loading package")):
        info = {"stage": "Download complete", "detail": info["stage"] + "…",
                "percent": 100, "amount": total}
    return info


def installed_progress(lines, log_path=Path("/var/log/pacman.log")):
    """Count committed packages when following an older, non-terminal update."""
    count = next((m[1] for line in lines if (m := re.match(r"Packages \((\d+)\)", line))), None)
    if not count or not int(count):
        return None
    try:
        with log_path.open("rb") as log:
            log.seek(max(0, os.fstat(log.fileno()).st_size - 262144))
            events = log.read().decode(errors="replace").split("[PACMAN] Running ")[-1]
    except OSError:
        return None
    if not events.startswith("'/usr/bin/pacman -Syu --noconfirm'") or "[ALPM] transaction started" not in events:
        return None
    done = len(re.findall(r"\[ALPM\] (?:installed|upgraded|downgraded|reinstalled) ", events))
    if "[ALPM] transaction completed" in events:
        return {"stage": "Finishing system changes", "detail": "System packages installed", "percent": 100}
    return {"stage": "Installing packages", "detail": f"{done} of {count} packages installed",
            "percent": min(100, done * 100 // int(count))}


def flatpak_progress(sd, lines):
    """Measure deployed items against the known queue, including new runtimes."""
    import collections
    planned = collections.Counter(item["name"] for item in
                                  (read_json(sd / "updates.json") or {}).get("flatpak", []))
    started = set()
    for line in lines:
        match = re.match(r"(?:Updating|Installing) (?:app|runtime)/([^/]+)/[^/]+/(\S+)", line)
        if match:
            started.add(match.groups())
    if not started or not planned:
        return {}
    try:
        stamp = next((line.split()[-1] for line in lines if line.startswith("NOVA-UPDATE-START ")), None)
        if not stamp:
            stamp = subprocess.check_output(["stat", "-c", "%W", sd / "update.log"], timeout=1)
        if int(stamp) <= 0:
            return {}
        since = time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(int(stamp)))
        history = subprocess.check_output(
            ["flatpak", "history", "--since=" + since, "--columns=change,application,branch"],
            text=True, env={**os.environ, "LC_ALL": "C"}, timeout=2)
    except (OSError, ValueError, subprocess.SubprocessError):
        return {}
    deployed = {tuple(row.split("\t")[1:]) for row in history.splitlines()
                if row.startswith(("deploy update\t", "deploy install\t"))}
    done = len(started & deployed)
    total = sum((planned | collections.Counter(name for name, branch in started)).values())
    return {"percent": done * 100 // total, "detail": f"{done} of {total} known Flatpak items installed"}


def update_state(sd=None):
    """What the Settings page shows: running, the last log lines, the result."""
    sd = sd or state_dir()
    running = update_running(sd)
    try:
        text = (sd / "update.log").read_text(errors="replace")
        started = (sd / "update.log").stat().st_mtime
    except OSError:
        text, started = "", 0
    lines = text.splitlines()
    result = ""
    if any(l.startswith("NOVA-UPDATE-DONE") for l in lines):
        result = "done"
    elif any(l.startswith("NOVA-UPDATE-FAILED") for l in lines) or (lines and not running):
        # pkexec exits 126 when the password prompt is dismissed
        result = "cancelled" if any(l.strip() == "NOVA-UPDATE-FAILED 126" for l in lines) else "failed"
    shown = [l for l in lines if not l.startswith("NOVA-UPDATE-")]
    while shown and not shown[-1].strip():
        shown.pop()
    progress = update_progress(shown) if running else {}
    if progress.get("stage") == "Updating Flatpak apps":
        progress.update(flatpak_progress(sd, lines))
    if running and "percent" not in progress and progress.get("stage") == "Installing packages":
        progress = installed_progress(shown) or progress
    return {"running": running, "result": "" if running else result, "lines": shown[-200:],
            "changed": started, "progress": progress}


def run_logged_update(sd=None):
    """`update --log`: the Settings page starts this detached, so closing the
    page (or restarting the shell) cannot stop pacman halfway. Output goes to
    update.log, which the page follows; the lock keeps it to one at a time."""
    sd = sd or state_dir()
    lock = update_lock(sd)
    if lock is None:
        print("An update is already running.", file=sys.stderr)
        return 3
    with lock, open(sd / "update.log", "w", buffering=1) as log:
        print("NOVA-UPDATE-START", int(time.time()), file=log)
        return run_update(log)


def run_update(out=sys.stdout, runner=None):
    """Update the system: pacman (through pkexec), then Flatpak. Streams output."""
    def stream(argv):
        out.write("$ " + " ".join(argv) + "\n")
        out.flush()
        if argv[0] == "pkexec":
            return stream_pacman(argv, out)
        try:
            p = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                 stdin=subprocess.DEVNULL, bufsize=1, env={**os.environ, "LC_ALL": "C"})
        except FileNotFoundError:
            out.write(f"{argv[0]}: not installed\n")
            return 127
        for line in p.stdout:
            out.write(line)
            out.flush()
        return p.wait()

    code = stream(root_cmd(["/usr/bin/pacman", "-Syu", "--noconfirm"]))
    if code != 0:
        out.write("\nNOVA-UPDATE-FAILED " + str(code) + "\n")
        return code
    if shutil.which("flatpak"):
        code = stream(["flatpak", "update", "-y", "--noninteractive"])
        if code:
            out.write("\nNOVA-UPDATE-FAILED flatpak " + str(code) + "\n")
            return code
    try:
        (state_dir() / "updates.json").unlink()
    except OSError:
        pass
    out.write("\nNOVA-UPDATE-DONE\n")
    return 0


# ---------------------------------------------------------------- CLI

USAGE = """usage: nova-health COMMAND
  check [--refresh]     print the health report as JSON (--refresh asks for updates now)
  quick                 the report without the slower space breakdown
  notify                check (refreshing updates when due) and notify about new problems
  act ACTION [ARG...]   run one fix and print the result as JSON
  update [--log]        update the system (pacman with a password prompt, then Flatpak);
                        --log writes to update.log in the state folder instead
  update-state          print whether an update runs, its last output and result
"""


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] in ("-h", "--help"):
        print(USAGE, end="")
        return 0 if argv else 2
    cmd, rest = argv[0], argv[1:]
    if cmd == "check":
        print(json.dumps(gather(refresh_updates="--refresh" in rest)))
        return 0
    if cmd == "quick":
        print(json.dumps(gather(with_space=False)))
        return 0
    if cmd == "notify":
        report = gather(with_space=False)
        notify(report)
        return 0
    if cmd == "act" and rest:
        print(json.dumps(do_action(rest[0], rest[1:])))
        return 0
    if cmd == "update":
        return run_logged_update() if "--log" in rest else run_update()
    if cmd == "update-state":
        print(json.dumps(update_state()))
        return 0
    print(USAGE, end="", file=sys.stderr)
    return 2
