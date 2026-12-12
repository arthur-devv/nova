"""Nova settings watcher: detects changes, regenerates files, reloads Hyprland.

Standard library only. Commands are always run as argument lists without a
shell. Logs and notifications never contain settings values or command output.
"""

import ctypes
import ctypes.util
import errno
import fcntl
import hashlib
import os
import select
import shutil
import signal
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

DEBOUNCE_SECONDS = 0.3
ACTION_TIMEOUT = 20.0
RELOAD_TIMEOUT = 10.0
RELOAD_MIN_INTERVAL = 2.0
NOTIFY_MIN_INTERVAL = 30.0
POLL_INTERVAL = 2.0

REASON_SETTINGS = "Settings contain errors; the last good settings are still in use."
REASON_ACTION = "A settings update failed; see the Nova settings watcher log."

COMPILE = "compile"
BASE = "base"

# Test switches (environment): disable inotify, shorten timeouts.
ENV_NO_INOTIFY = "NOVA_WATCH_NO_INOTIFY"
ENV_ACTION_TIMEOUT = "NOVA_WATCH_ACTION_TIMEOUT"
ENV_RELOAD_TIMEOUT = "NOVA_WATCH_RELOAD_TIMEOUT"


# ------------------------------------------------------------------ paths

def _home():
    return Path(os.environ.get("HOME") or os.path.expanduser("~"))


def _abs_env(name):
    value = os.environ.get(name)
    return Path(value) if value and value.startswith("/") else None


def settings_path():
    base = _abs_env("XDG_CONFIG_HOME") or _home() / ".config"
    return base / "nova" / "settings.json"


def hypr_dir():
    return _home() / ".config" / "hypr"


def watched_inputs():
    """Settings file first, then the inputs that trigger ``nova-base``."""
    home = _home()
    config = _abs_env("XDG_CONFIG_HOME") or home / ".config"
    cache = _abs_env("XDG_CACHE_HOME") or home / ".cache"
    hypr = hypr_dir()
    return [
        settings_path(),
        hypr / "aurora-appearance.json",
        hypr / "config" / "cursor.conf",
        config / "nova" / "idle.json",
        hypr / "scripts" / "quickshell" / "aurora-theme.json",
        cache / "nova" / "theme" / "palette.json",
    ]


def generated_files():
    hypr = hypr_dir()
    return [hypr / "nova" / "base.lua", hypr / "nova" / "settings.lua"]


def idle_file():
    return hypr_dir() / "hypridle.conf"


# ---------------------------------------------------------- pure decisions

def actions_for(changed, settings=None, inputs=None):
    """Actions for a set of changed paths: compile first, then base."""
    settings = Path(settings) if settings is not None else settings_path()
    changed = {Path(p) for p in changed}
    actions = []
    if settings in changed:
        actions.append(COMPILE)
    if any(p != settings for p in changed):
        actions.append(BASE)
    return actions


def reload_decision(before, after, signature):
    """Return ``(decision, log_line)``; decision is none, reload or skipped."""
    if before == after:
        return "none", None
    if not signature:
        return "skipped", "reload skipped: not inside Hyprland"
    return "reload", None


class ReloadLimiter:
    """At most one reload per interval; a blocked request runs once later."""

    def __init__(self, clock=time.monotonic, interval=RELOAD_MIN_INTERVAL):
        self.clock = clock
        self.interval = interval
        self.last = None
        self.pending = False

    def request(self):
        """True when the reload may run now; otherwise it is deferred."""
        now = self.clock()
        if self.last is None or now - self.last >= self.interval:
            self.last = now
            self.pending = False
            return True
        self.pending = True
        return False

    def due(self):
        """True once, when a deferred reload may run."""
        if self.pending and self.clock() - self.last >= self.interval:
            self.last = self.clock()
            self.pending = False
            return True
        return False

    def seconds_until_due(self):
        if not self.pending:
            return None
        return max(0.0, self.last + self.interval - self.clock())


class NotifyLimiter:
    """Allow one notification per interval."""

    def __init__(self, clock=time.monotonic, interval=NOTIFY_MIN_INTERVAL):
        self.clock = clock
        self.interval = interval
        self.last = None

    def allow(self):
        now = self.clock()
        if self.last is not None and now - self.last < self.interval:
            return False
        self.last = now
        return True


# ------------------------------------------------------------- utilities

def sha256_of(path):
    try:
        return hashlib.sha256(Path(path).read_bytes()).hexdigest()
    except OSError:
        return None


def identity(path):
    try:
        st = os.stat(path)
    except OSError:
        return None
    return (st.st_ino, st.st_size, st.st_mtime_ns)


def find_command(name):
    local = _home() / ".local" / "bin" / name
    if local.is_file() and os.access(local, os.X_OK):
        return str(local)
    return shutil.which(name)


def _float_env(name, default):
    try:
        value = float(os.environ.get(name, ""))
        return value if value > 0 else default
    except ValueError:
        return default


class Stop(Exception):
    pass


# ---------------------------------------------------------------- inotify

_IN_MODIFY = 0x2
_IN_CLOSE_WRITE = 0x8
_IN_MOVED_FROM = 0x40
_IN_MOVED_TO = 0x80
_IN_CREATE = 0x100
_IN_DELETE = 0x200
_IN_DELETE_SELF = 0x400
_IN_MOVE_SELF = 0x800
_WATCH_MASK = (_IN_MODIFY | _IN_CLOSE_WRITE | _IN_MOVED_FROM | _IN_MOVED_TO
               | _IN_CREATE | _IN_DELETE | _IN_DELETE_SELF | _IN_MOVE_SELF)
_IN_NONBLOCK = os.O_NONBLOCK
_IN_CLOEXEC = os.O_CLOEXEC


class Inotify:
    """Minimal inotify wrapper using ctypes. Raises OSError if unavailable."""

    def __init__(self):
        name = ctypes.util.find_library("c")
        libc = ctypes.CDLL(name, use_errno=True)
        self._add = libc.inotify_add_watch
        self._add.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
        self._rm = libc.inotify_rm_watch
        self._rm.argtypes = [ctypes.c_int, ctypes.c_int]
        init = libc.inotify_init1
        init.argtypes = [ctypes.c_int]
        self.fd = init(_IN_NONBLOCK | _IN_CLOEXEC)
        if self.fd < 0:
            err = ctypes.get_errno()
            raise OSError(err, os.strerror(err))
        self.watches = {}  # path -> wd

    def watch(self, folder):
        folder = str(folder)
        if folder in self.watches:
            return True
        wd = self._add(self.fd, os.fsencode(folder), _WATCH_MASK)
        if wd < 0:
            return False
        self.watches[folder] = wd
        return True

    def forget_missing(self):
        """Drop watches on folders that no longer exist (kernel removed them)."""
        for folder in list(self.watches):
            if not os.path.isdir(folder):
                del self.watches[folder]

    def drain(self):
        try:
            while os.read(self.fd, 65536):
                pass
        except BlockingIOError:
            pass
        except OSError as exc:
            if exc.errno not in (errno.EAGAIN, errno.EINTR):
                raise

    def close(self):
        os.close(self.fd)


def nearest_existing_folder(path):
    """Parent folder of ``path``, or the closest existing ancestor."""
    folder = Path(path).parent
    while not folder.is_dir() and folder != folder.parent:
        folder = folder.parent
    return folder


# ---------------------------------------------------------------- watcher

class Watcher:
    def __init__(self, dry_run=False, no_reload=False, out=None,
                 clock=time.monotonic):
        self.dry_run = dry_run
        self.no_reload = no_reload
        self.out = out or sys.stdout
        self.clock = clock
        self.inputs = watched_inputs()
        self.settings = self.inputs[0]
        self.action_timeout = _float_env(ENV_ACTION_TIMEOUT, ACTION_TIMEOUT)
        self.reload_timeout = _float_env(ENV_RELOAD_TIMEOUT, RELOAD_TIMEOUT)
        self.reload_limiter = ReloadLimiter(clock)
        self.notify_limiter = NotifyLimiter(clock)
        self.stop_requested = False
        self.failed = False

    # -- logging and feedback
    def log(self, message):
        print(message, file=self.out, flush=True)

    def notify(self, reason):
        if self.dry_run or not self.notify_limiter.allow():
            return
        exe = find_command("notify-send")
        if exe is None:
            return
        self._run([exe, "--app-name", "Nova", "Settings problem", reason], 5.0)

    # -- process running
    def _run(self, argv, timeout):
        """Run argv without a shell. Returns exit status, or None on
        timeout/launch failure. Output is discarded."""
        try:
            proc = subprocess.Popen(
                argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            return None
        deadline = self.clock() + timeout
        while True:
            try:
                return proc.wait(timeout=0.05)
            except subprocess.TimeoutExpired:
                pass
            if self.clock() >= deadline or self.stop_requested:
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except OSError:
                    pass
                proc.wait()
                if self.stop_requested:
                    raise Stop()
                return None

    def run_action(self, action):
        if action == COMPILE:
            name, args = "nova-settings", ["compile"]
        else:
            name, args = "nova-base", []
        label = " ".join([name] + args)
        if self.dry_run:
            self.log("would run: " + label)
            return True
        exe = find_command(name)
        if exe is None:
            self.log("action failed: %s (command not found)" % label)
            self.notify(REASON_ACTION)
            return False
        status = self._run([exe] + args, self.action_timeout)
        if status == 0:
            self.log("action ok: " + label)
            return True
        if status is None:
            self.log("action failed: %s (timeout or launch error)" % label)
        elif action == COMPILE and status == 1:
            self.log("warning: %s reported settings errors; fallback output written" % label)
            self.notify(REASON_SETTINGS)
            return True
        else:
            self.log("action failed: %s (exit %d)" % (label, status))
        self.notify(REASON_ACTION)
        return False

    # -- reload policy
    def snapshot(self):
        return ([sha256_of(p) for p in generated_files()], sha256_of(idle_file()))

    def apply(self, actions):
        """Run actions, then reload per policy. Returns True if all succeeded."""
        before = self.snapshot()
        ok = True
        for action in actions:
            if not self.run_action(action):
                ok = False
        if self.dry_run:
            return ok
        after = self.snapshot()
        if not self.no_reload:
            self._maybe_reload(before[0], after[0])
            if before[1] != after[1]:
                self._restart_idle()
        if not ok:
            self.failed = True
        return ok

    def _maybe_reload(self, before, after):
        decision, line = reload_decision(
            before, after, os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"))
        if line:
            self.log(line)
        if decision == "reload":
            if self.reload_limiter.request():
                self._reload()
            else:
                self.log("reload deferred: rate limit")

    def _reload(self):
        exe = find_command("hyprctl")
        status = self._run([exe, "reload"], self.reload_timeout) if exe else None
        if status == 0:
            self.log("reload ok: hyprctl reload")
        else:
            self.log("action failed: hyprctl reload")
            self.failed = True
            self.notify(REASON_ACTION)

    def _restart_idle(self):
        exe = find_command("systemctl")
        if exe is None:
            return
        status = self._run(
            [exe, "--user", "try-restart", "hypridle.service"], self.reload_timeout)
        self.log("hypridle restart %s" % ("ok" if status == 0 else "failed"))

    # -- modes
    def run_once(self):
        self.apply([COMPILE, BASE])
        return 1 if self.failed else 0

    def run_forever(self):
        wake_r, wake_w = socket.socketpair()
        wake_r.setblocking(False)
        wake_w.setblocking(False)
        signal.set_wakeup_fd(wake_w.fileno())

        def handler(signum, frame):
            self.stop_requested = True

        signal.signal(signal.SIGTERM, handler)
        signal.signal(signal.SIGINT, handler)
        notifier = None
        if not os.environ.get(ENV_NO_INOTIFY):
            try:
                notifier = Inotify()
            except (OSError, AttributeError):
                notifier = None
        self.log("watching (%s)" % ("inotify" if notifier else "polling"))
        try:
            self.apply([COMPILE, BASE])
            self._loop(notifier, wake_r)
        except Stop:
            pass
        finally:
            signal.set_wakeup_fd(-1)
            if notifier:
                notifier.close()
        self.log("stopped")
        return 0

    def _arm(self, notifier):
        """Watch the nearest existing folder of every input.

        Returns True when a new folder was added: anything written there
        before the watch existed produced no event, so the caller rescans.
        """
        notifier.forget_missing()
        before = len(notifier.watches)
        for path in self.inputs:
            notifier.watch(nearest_existing_folder(path))
        return len(notifier.watches) > before

    def _scan(self, known):
        changed = set()
        for path in self.inputs:
            now = identity(path)
            if now != known.get(path):
                known[path] = now
                changed.add(path)
        return changed

    def _loop(self, notifier, wake_r):
        known = {p: identity(p) for p in self.inputs}
        pending = set()
        deadline = None
        while not self.stop_requested:
            rescan = bool(notifier) and self._arm(notifier)
            timeout = None if notifier else POLL_INTERVAL
            now = self.clock()
            if deadline is not None:
                timeout = max(0.0, deadline - now)
            due_in = self.reload_limiter.seconds_until_due()
            if due_in is not None:
                timeout = due_in if timeout is None else min(timeout, due_in)
            if rescan:
                timeout = 0.0
            fds = [wake_r] + ([notifier.fd] if notifier else [])
            try:
                ready, _, _ = select.select(fds, [], [], timeout)
            except InterruptedError:
                continue
            if wake_r in ready:
                try:
                    wake_r.recv(4096)
                except OSError:
                    pass
                if self.stop_requested:
                    break
            if notifier and notifier.fd in ready:
                notifier.drain()
            changed = self._scan(known)
            if changed:
                pending |= changed
                deadline = self.clock() + DEBOUNCE_SECONDS
            if deadline is not None and self.clock() >= deadline:
                actions = actions_for(pending, self.settings)
                pending = set()
                deadline = None
                self.apply(actions)
            if self.reload_limiter.due() and not self.no_reload:
                self._reload()


# ------------------------------------------------------------------- lock

def acquire_lock():
    """Take the single-instance lock. Returns the open file or None if held."""
    import novapaths
    try:
        folder = novapaths.runtime("settings-watch")
    except (novapaths.PathsError, ValueError, OSError):
        folder = novapaths.state("settings-watch")
    handle = open(folder / "lock", "a+")
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        handle.close()
        return None
    return handle


def main(argv=None):
    import argparse

    class Parser(argparse.ArgumentParser):
        def error(self, message):
            self.print_usage(sys.stderr)
            sys.exit(2)

    parser = Parser(prog="nova-settings-watch", allow_abbrev=False,
                    description="Apply Nova settings changes to the desktop.")
    parser.add_argument("--once", action="store_true", help="one full pass, then exit")
    parser.add_argument("--dry-run", action="store_true", help="print actions, run nothing")
    parser.add_argument("--no-reload", action="store_true", help="never call hyprctl or systemctl")
    args = parser.parse_args(argv)

    watcher = Watcher(dry_run=args.dry_run, no_reload=args.no_reload)
    if args.dry_run:
        return watcher.run_once()
    if args.once:
        return watcher.run_once()
    lock = acquire_lock()
    if lock is None:
        print("nova-settings-watch: another instance is already running")
        return 0
    return watcher.run_forever()
