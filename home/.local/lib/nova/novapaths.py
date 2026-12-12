"""Nova Paths: the single source of Nova's cache, state, runtime and log folders.

Folder rules are fixed by the Nova contracts (C1). Every function returns an
existing folder as a ``pathlib.Path``. Standard library only.
"""

import errno
import os
import re
import stat
from pathlib import Path

__all__ = ["cache", "state", "runtime", "logs", "migrate", "PathsError"]

KINDS = ("cache", "state", "runtime", "logs")
RESERVED_AREAS = ("logs",)
MARKER_NAME = ".migrated-v1"

_AREA_RE = re.compile(r"[a-z0-9][a-z0-9-]{0,63}")
_PRIVATE = 0o700


class PathsError(OSError):
    """A folder is missing, insecure, not owned by the user or cannot be created."""


# Indirection so tests can simulate a different owner without being root.
def _euid():
    return os.geteuid()


# ---------------------------------------------------------------- validation

def valid_area(area):
    """True when ``area`` is a legal, non-reserved area name."""
    return (
        isinstance(area, str)
        and _AREA_RE.fullmatch(area) is not None
        and area not in RESERVED_AREAS
    )


def _check_area(area):
    if not isinstance(area, str):
        raise ValueError("area must be a string")
    if not valid_area(area):
        raise ValueError("invalid area name: %r" % (area,))


# ----------------------------------------------------------- path resolution

def _clean(path):
    """Collapse repeated slashes and '.' parts of an absolute path (keeps '..')."""
    parts = [p for p in path.split("/") if p not in ("", ".")]
    return "/" + "/".join(parts)


def _absolute_env(name):
    value = os.environ.get(name)
    if value and value.startswith("/") and "\0" not in value:
        return _clean(value)
    return None


def _home():
    home = _absolute_env("HOME")
    if home is None:
        raise PathsError(errno.ENOENT, "HOME is not set to an absolute path")
    return home


def _xdg_base(var, default_rel):
    value = _absolute_env(var)
    if value is not None:
        return value
    return _clean(_home() + "/" + default_rel)


def _base_dir(kind):
    """The XDG folder that holds ``nova/`` for this kind."""
    if kind == "cache":
        return _xdg_base("XDG_CACHE_HOME", ".cache")
    if kind in ("state", "logs"):
        return _xdg_base("XDG_STATE_HOME", ".local/state")
    value = _absolute_env("XDG_RUNTIME_DIR")
    if value is None:
        raise PathsError(errno.ENOENT, "XDG_RUNTIME_DIR is unset, empty or relative")
    return value


def _env_signature(kind):
    names = {
        "cache": ("HOME", "XDG_CACHE_HOME"),
        "state": ("HOME", "XDG_STATE_HOME"),
        "logs": ("HOME", "XDG_STATE_HOME"),
        "runtime": ("XDG_RUNTIME_DIR",),
    }[kind]
    return tuple(os.environ.get(n) for n in names)


# ------------------------------------------------------ safe folder creation

def _ensure_dir(path, private):
    """Create ``path`` (one level) or verify it; never follow a symlink.

    With ``private`` the folder must be 0700 and owned by us: looser modes are
    tightened when we own it, and a foreign-owned folder is an error.
    """
    try:
        os.mkdir(path, _PRIVATE)
    except FileExistsError:
        pass
    except OSError as exc:
        raise PathsError(exc.errno, "cannot create folder: %s" % exc.strerror) from exc

    try:
        st = os.lstat(path)
    except OSError as exc:
        raise PathsError(exc.errno, "cannot inspect folder: %s" % exc.strerror) from exc
    if stat.S_ISLNK(st.st_mode):
        raise PathsError(errno.ELOOP, "refusing to use a symlink: %s" % path)
    if not stat.S_ISDIR(st.st_mode):
        raise PathsError(errno.ENOTDIR, "not a folder: %s" % path)
    if not private:
        return

    if st.st_uid != _euid():
        raise PathsError(errno.EPERM, "folder is owned by another user: %s" % path)
    if stat.S_IMODE(st.st_mode) != _PRIVATE:
        _tighten(path)


def _tighten(path):
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
    try:
        fd = os.open(path, flags)
    except OSError as exc:
        raise PathsError(exc.errno, "cannot open folder: %s" % exc.strerror) from exc
    try:
        st = os.fstat(fd)
        if not stat.S_ISDIR(st.st_mode) or st.st_uid != _euid():
            raise PathsError(errno.EPERM, "folder is not ours: %s" % path)
        os.fchmod(fd, _PRIVATE)
    except OSError as exc:
        if isinstance(exc, PathsError):
            raise
        raise PathsError(exc.errno, "cannot set mode 0700: %s" % exc.strerror) from exc
    finally:
        os.close(fd)


def _make_base(path):
    """Create the XDG base folder and missing parents (symlinked parents are fine)."""
    try:
        os.makedirs(path, _PRIVATE, exist_ok=True)
    except OSError as exc:
        raise PathsError(exc.errno, "cannot create folder: %s" % exc.strerror) from exc


def _check_runtime_dir(path):
    try:
        st = os.stat(path)
    except OSError as exc:
        raise PathsError(exc.errno, "XDG_RUNTIME_DIR is unusable: %s" % exc.strerror) from exc
    if not stat.S_ISDIR(st.st_mode):
        raise PathsError(errno.ENOTDIR, "XDG_RUNTIME_DIR is not a folder")
    if st.st_uid != _euid():
        raise PathsError(errno.EPERM, "XDG_RUNTIME_DIR is not owned by the current user")
    if stat.S_IMODE(st.st_mode) != _PRIVATE:
        raise PathsError(errno.EPERM, "XDG_RUNTIME_DIR must have mode 0700")


def _create(kind, area):
    base = _base_dir(kind)
    if kind == "runtime":
        _check_runtime_dir(base)
    else:
        _make_base(base)
    private = kind in ("runtime", "logs")
    nova = base + "/nova"
    # state/nova holds logs/, so it is private even for plain state lookups.
    _ensure_dir(nova, private or kind == "state")
    path = nova
    if kind == "logs":
        path += "/logs"
        _ensure_dir(path, True)
    path += "/" + area
    _ensure_dir(path, private)
    return path


# ------------------------------------------------------------ public lookups

_memo = {}


def _lookup(kind, area):
    _check_area(area)
    key = (kind, area, _env_signature(kind))
    known = _memo.get(key)
    if known is not None:
        try:
            if stat.S_ISDIR(os.lstat(known).st_mode):  # the only stat on the fast path
                return Path(known)
        except OSError:
            pass
        _memo.pop(key, None)
    path = _create(kind, area)
    _memo[key] = path
    return Path(path)


def cache(area):
    return _lookup("cache", area)


def state(area):
    return _lookup("state", area)


def runtime(area):
    return _lookup("runtime", area)


def logs(area):
    return _lookup("logs", area)


_LOOKUPS = {"cache": cache, "state": state, "runtime": runtime, "logs": logs}


def lookup(kind, area):
    """Dispatch by kind name (used by the command-line tool)."""
    return _LOOKUPS[kind](area)


# ----------------------------------------------------------------- migration

_SKIP_NAMES = ("qmlcache", "crashes")


def _old_root(var, default_rel):
    return _xdg_base(var, default_rel) + "/quickshell"


def _copy_file(src, dst, src_st):
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC
    in_fd = os.open(src, flags)
    try:
        if not stat.S_ISREG(os.fstat(in_fd).st_mode):
            raise OSError(errno.EINVAL, "not a regular file")
        out_fd = os.open(
            dst,
            os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW | os.O_CLOEXEC,
            0o600,
        )
        try:
            while True:
                chunk = os.read(in_fd, 1 << 20)
                if not chunk:
                    break
                view = memoryview(chunk)
                while view:
                    view = view[os.write(out_fd, view):]
            os.fchmod(out_fd, stat.S_IMODE(src_st.st_mode) & 0o777)
            os.utime(out_fd, ns=(src_st.st_atime_ns, src_st.st_mtime_ns))
        finally:
            os.close(out_fd)
    finally:
        os.close(in_fd)


class _Report:
    def __init__(self):
        self.copied = 0
        self.skipped = 0
        self.conflicts = []
        self.failures = []


def _copy_tree(src, dst, label, report):
    """Copy the contents of folder ``src`` into existing folder ``dst``."""
    try:
        entries = sorted(os.scandir(src), key=lambda e: e.name)
    except OSError as exc:
        report.failures.append("%s: %s" % (label, exc.strerror))
        return
    for entry in entries:
        name_label = label + "/" + entry.name
        target = dst + "/" + entry.name
        try:
            st = entry.stat(follow_symlinks=False)
            if stat.S_ISLNK(st.st_mode):
                report.skipped += 1
            elif stat.S_ISDIR(st.st_mode):
                _copy_dir(entry.path, target, name_label, st, report)
            elif stat.S_ISREG(st.st_mode):
                _copy_one_file(entry.path, target, name_label, st, report)
            else:
                report.skipped += 1
        except OSError as exc:
            report.failures.append("%s: %s" % (name_label, exc.strerror))


def _copy_one_file(src, dst, label, st, report):
    try:
        _copy_file(src, dst, st)
    except FileExistsError:
        report.conflicts.append(label)
    else:
        report.copied += 1


def _copy_dir(src, dst, label, st, report):
    try:
        os.mkdir(dst, _PRIVATE)
    except FileExistsError:
        dst_st = os.lstat(dst)
        if not stat.S_ISDIR(dst_st.st_mode):  # symlink or file in the way
            report.conflicts.append(label)
            return
        created = False
    else:
        created = True
    _copy_tree(src, dst, label, report)
    if created:  # no group/other write bits on folders we create
        os.chmod(dst, stat.S_IMODE(st.st_mode) & 0o755 | _PRIVATE)
        os.utime(dst, ns=(st.st_atime_ns, st.st_mtime_ns))


def _migrate_kind(kind, root, report):
    try:
        root_st = os.lstat(root)
    except FileNotFoundError:
        return
    except OSError as exc:
        report.failures.append("%s: %s" % (kind, exc.strerror))
        return
    if not stat.S_ISDIR(root_st.st_mode):  # includes a symlinked root
        report.skipped += 1
        return
    try:
        names = sorted(os.listdir(root))
    except OSError as exc:
        report.failures.append("%s: %s" % (kind, exc.strerror))
        return
    for name in names:
        label = kind + "/" + name
        if name in _SKIP_NAMES or name.startswith("qt") or not valid_area(name):
            report.skipped += 1
            continue
        src = root + "/" + name
        try:
            st = os.lstat(src)
            if not stat.S_ISDIR(st.st_mode):  # symlinks, stray files
                report.skipped += 1
                continue
            dst = str(lookup(kind, name))
        except OSError as exc:
            report.failures.append("%s: %s" % (label, exc.strerror))
            continue
        _copy_tree(src, dst, label, report)


def _write_marker(path):
    fd = os.open(
        path,
        os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW | os.O_CLOEXEC,
        0o600,
    )
    try:
        os.write(fd, b"1\n")
    finally:
        os.close(fd)


def migrate(force=False):
    """Copy state from the old Quickshell folders. Never deletes or overwrites.

    Returns a dict: ``copied``, ``skipped``, ``conflicts`` (int), ``failures``
    (int), ``conflict_list``, ``failure_list`` and ``already_done``.
    """
    report = _Report()
    state_base = _xdg_base("XDG_STATE_HOME", ".local/state")
    marker = state_base + "/nova/" + MARKER_NAME
    if not force and os.path.lexists(marker):
        return _result(report, already_done=True)

    _migrate_kind("cache", _old_root("XDG_CACHE_HOME", ".cache"), report)
    _migrate_kind("state", _old_root("XDG_STATE_HOME", ".local/state"), report)

    if not report.failures:
        try:
            _make_base(state_base)
            _ensure_dir(state_base + "/nova", True)
            _write_marker(marker)
        except OSError as exc:
            report.failures.append("marker: %s" % (exc.strerror or exc))
    return _result(report, already_done=False)


def _result(report, already_done):
    return {
        "copied": report.copied,
        "skipped": report.skipped,
        "conflicts": len(report.conflicts),
        "failures": len(report.failures),
        "conflict_list": list(report.conflicts),
        "failure_list": list(report.failures),
        "already_done": already_done,
    }
