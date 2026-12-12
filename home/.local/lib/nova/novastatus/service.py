"""Service core: event loop, state publishing and the control socket."""

import errno
import fcntl
import json
import os
import selectors
import signal
import socket
import stat
import struct
import sys
import time
from pathlib import Path

from . import SCHEMA

MAX_LINE = 4096
MIN_WRITE_INTERVAL = 0.1  # B6: at most 10 rewrites per second
STATE_NAME = "state.json"
SOCKET_NAME = "control.sock"
LOCK_NAME = "service.lock"


REQUEST_OPS = ("volume", "mute", "bluetooth-power", "wifi")
SOURCE_OF_OP = {"volume": "audio", "mute": "audio", "bluetooth-power": "bluetooth",
                "wifi": "network"}


def _is_int(value, low: int, high: int) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and low <= value <= high


def parse_request(op: str, request: dict):
    """Validated arguments of a B5 request, or an error text."""
    if op in ("bluetooth-power", "wifi"):
        value = request.get("value")
        return value if isinstance(value, bool) else "invalid value"
    target = request.get("target")
    if target not in ("sink", "source"):
        return "invalid target"
    if op == "mute":
        value = request.get("value")
        if isinstance(value, bool) or value == "toggle":
            return target, value
        return "invalid value"
    has_set, has_step = "set" in request, "step" in request
    if has_set == has_step:
        return "invalid volume request"
    if has_set:
        return (target, request["set"], None) if _is_int(request["set"], 0, 150) else "invalid volume"
    return (target, None, request["step"]) if _is_int(request["step"], -100, 100) else "invalid step"


class AlreadyRunning(Exception):
    pass


def peer_uid(sock: socket.socket) -> int:
    creds = sock.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("3i"))
    return struct.unpack("3i", creds)[1]


class Connection:
    def __init__(self, sock):
        self.sock = sock
        self.buffer = b""
        self.discarding = False  # inside an oversize line, skip to newline
        self.watching = False


class Service:
    def __init__(self, directory, sources, *, clock=time.monotonic, wall=time.time,
                 waiter=None, uid=None, peer_uid_fn=peer_uid,
                 min_write_interval=MIN_WRITE_INTERVAL, log=None):
        self.dir = Path(directory)
        self.state_path = self.dir / STATE_NAME
        self.socket_path = self.dir / SOCKET_NAME
        self.sources = list(sources)
        self.clock = clock
        self.wall = wall
        self.waiter = waiter or (lambda sel, timeout: sel.select(timeout))
        self.uid = os.getuid() if uid is None else uid
        self.peer_uid_fn = peer_uid_fn
        self.min_write_interval = min_write_interval
        self.log = log or (lambda msg: print(msg, file=sys.stderr, flush=True))
        self.iterations = 0
        self.writes = 0
        self._selector = selectors.DefaultSelector()
        self._listener = None
        self._lock_fd = None
        self._conns = {}
        self._stream_owner = {}
        self._stream_fds = {}
        self._published = None
        self._dirty = False
        self._last_write = None
        self._stop = False
        self._wake_r, self._wake_w = socket.socketpair()
        self._wake_r.setblocking(False)
        self._wake_w.setblocking(False)

    # -- lifecycle ---------------------------------------------------------
    def start(self) -> None:
        self._acquire()
        self._listener = self._bind()
        self._selector.register(self._listener, selectors.EVENT_READ, ("listen", None))
        self._selector.register(self._wake_r, selectors.EVENT_READ, ("wake", None))
        now = self.clock()
        for source in self.sources:
            source.subscribe(self._on_change)
            source.start(now)
        self._sync_streams()
        self._dirty = True
        self._flush(now)

    def stop(self) -> None:
        for conn in list(self._conns.values()):
            self._drop(conn)
        for source in self.sources:
            source.stop()
        if self._listener is not None:
            try:
                self._selector.unregister(self._listener)
            except (KeyError, ValueError):
                pass
            self._listener.close()
            self._listener = None
            try:
                self.socket_path.unlink()
            except OSError:
                pass
        self._selector.close()
        self._wake_r.close()
        self._wake_w.close()
        if self._lock_fd is not None:
            os.close(self._lock_fd)
            self._lock_fd = None

    def request_stop(self) -> None:
        """Safe to call from a signal handler."""
        self._stop = True
        try:
            self._wake_w.send(b"x")
        except OSError:
            pass

    def serve_forever(self) -> None:
        self.start()
        try:
            while not self._stop:
                self.run_once()
            self._flush(self.clock(), force=True)
        finally:
            self.stop()

    def _acquire(self) -> None:
        """One instance per user: lock, probe a live socket, drop a stale one."""
        fd = os.open(self.dir / LOCK_NAME, os.O_CREAT | os.O_RDWR, 0o600)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            os.close(fd)
            raise AlreadyRunning("a nova-status instance is already running")
        self._lock_fd = fd
        try:
            mode = os.lstat(self.socket_path).st_mode
        except FileNotFoundError:
            return
        if not stat.S_ISSOCK(mode):
            raise OSError(errno.EEXIST, f"{self.socket_path} exists and is not a socket")
        probe = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        probe.settimeout(1.0)
        try:
            probe.connect(str(self.socket_path))
        except (ConnectionRefusedError, FileNotFoundError):
            self.socket_path.unlink(missing_ok=True)  # stale
        except OSError:
            self.socket_path.unlink(missing_ok=True)
        else:
            os.close(fd)
            self._lock_fd = None
            raise AlreadyRunning("a nova-status instance is already running")
        finally:
            probe.close()

    def _bind(self) -> socket.socket:
        listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        old = os.umask(0o177)
        try:
            listener.bind(str(self.socket_path))
        finally:
            os.umask(old)
        os.chmod(self.socket_path, 0o600)
        listener.listen(16)
        listener.setblocking(False)
        return listener

    # -- event loop --------------------------------------------------------
    def run_once(self, max_timeout=None) -> None:
        now = self.clock()
        timeout = self._timeout(now)
        if max_timeout is not None:
            timeout = max_timeout if timeout is None else min(timeout, max_timeout)
        events = self.waiter(self._selector, timeout)
        self.iterations += 1
        for key, _mask in events:
            kind, obj = key.data
            if kind == "listen":
                self._accept()
            elif kind == "conn":
                self._read_conn(obj)
            elif kind == "stream":
                self._on_stream(obj)
            elif kind == "wake":
                try:
                    self._wake_r.recv(64)
                except OSError:
                    pass
        now = self.clock()
        for source in self.sources:
            if source.next_due is not None and source.next_due <= now:
                source.on_timer(now)
        self._sync_streams()
        self._flush(now)

    def _timeout(self, now):
        deadlines = [s.next_due for s in self.sources if s.next_due is not None]
        if self._dirty and self._last_write is not None:
            deadlines.append(self._last_write + self.min_write_interval)
        if not deadlines:
            return None
        return max(0.0, min(deadlines) - now)

    def _sync_streams(self) -> None:
        """Watch the streams the sources have now; forget the ones they closed."""
        current = {}
        for source in self.sources:
            for stream in source.event_streams():
                current[stream] = source
        for stream in [s for s in self._stream_owner if s not in current]:
            del self._stream_owner[stream]
            try:
                self._selector.unregister(self._stream_fds.pop(stream))
            except (KeyError, ValueError, OSError):
                pass
        for stream, source in current.items():
            if stream not in self._stream_owner:
                self._stream_owner[stream] = source
                self._stream_fds[stream] = stream.fileno()
                self._selector.register(stream.fileno(), selectors.EVENT_READ,
                                        ("stream", stream))

    def _on_stream(self, stream) -> None:
        source = self._stream_owner.get(stream)
        if source is None:
            return
        source.on_event(stream, self.clock())
        self._sync_streams()

    # -- state publishing --------------------------------------------------
    def _document_sources(self) -> dict:
        return {s.name: s.snapshot() for s in self.sources}

    def _on_change(self, _source) -> None:
        self._dirty = True

    def _flush(self, now: float, force: bool = False) -> None:
        if not (self._dirty or force):
            return
        sources = self._document_sources()
        if sources == self._published:
            self._dirty = False
            return
        if (not force and self._last_write is not None
                and now - self._last_write < self.min_write_interval):
            self._dirty = True
            return
        document = {"schema": SCHEMA, "updated": self.wall(), "sources": sources}
        try:
            self._write_state(document)
        except OSError as exc:
            self.log(f"nova-status: cannot write state: {exc}")
            self._dirty = False
            return
        self._published = sources
        self._last_write = now
        self._dirty = False
        self.writes += 1

    def _write_state(self, document: dict) -> None:
        tmp = self.dir / f".{STATE_NAME}.{os.getpid()}.tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(document, handle, separators=(",", ":"))
            os.replace(tmp, self.state_path)
        except BaseException:
            tmp.unlink(missing_ok=True)
            raise

    # -- control socket ----------------------------------------------------
    def _accept(self) -> None:
        while True:
            try:
                sock, _ = self._listener.accept()
            except (BlockingIOError, InterruptedError):
                return
            except OSError:
                return
            try:
                allowed = self.peer_uid_fn(sock) == self.uid
            except OSError:
                allowed = False
            if not allowed:
                sock.close()
                continue
            sock.setblocking(False)
            conn = Connection(sock)
            self._conns[sock.fileno()] = conn
            self._selector.register(sock, selectors.EVENT_READ, ("conn", conn))

    def _drop(self, conn: Connection) -> None:
        if conn.sock.fileno() in self._conns:
            del self._conns[conn.sock.fileno()]
        try:
            self._selector.unregister(conn.sock)
        except (KeyError, ValueError):
            pass
        conn.sock.close()
        if conn.watching:
            conn.watching = False
            self._set_system_watcher(False)

    def _read_conn(self, conn: Connection) -> None:
        try:
            data = conn.sock.recv(8192)
        except (BlockingIOError, InterruptedError):
            return
        except OSError:
            data = b""
        if not data:
            self._drop(conn)
            return
        conn.buffer += data
        while True:
            newline = conn.buffer.find(b"\n")
            if conn.discarding:
                if newline < 0:
                    conn.buffer = b""
                    return
                conn.buffer = conn.buffer[newline + 1:]
                conn.discarding = False
                continue
            if newline < 0:
                if len(conn.buffer) > MAX_LINE:
                    conn.buffer = b""
                    conn.discarding = True
                    if not self._reply(conn, False, "request too large"):
                        return
                return
            line, conn.buffer = conn.buffer[:newline], conn.buffer[newline + 1:]
            if len(line) > MAX_LINE:
                ok, error = False, "request too large"
            else:
                ok, error = self._handle_line(conn, line)
            if not self._reply(conn, ok, error):
                return

    def _reply(self, conn: Connection, ok: bool, error) -> bool:
        payload = json.dumps({"ok": ok, "error": error}).encode() + b"\n"
        try:
            conn.sock.send(payload)
            return True
        except OSError:
            self._drop(conn)
            return False

    def _handle_line(self, conn: Connection, line: bytes):
        try:
            request = json.loads(line.decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            return False, "invalid JSON"
        if not isinstance(request, dict) or not isinstance(request.get("op"), str):
            return False, "invalid request"
        op = request["op"]
        now = self.clock()
        if op == "refresh":
            for source in self.sources:
                source.refresh(now)
            self._flush(now)
            return True, None
        if op == "set-profile":
            profile = self._source("profile")
            value = request.get("value")
            if profile is None:
                return False, "power profiles are not available"
            if not isinstance(value, str):
                return False, "invalid profile"
            ok, error = profile.set_profile(value, now)
            self._flush(now)
            return ok, error
        if op in REQUEST_OPS:
            return self._handle_status_request(op, request, now)
        if op == "watch":
            if request.get("source") != "system" or self._source("system") is None:
                return False, "unknown source"
            if not conn.watching:
                conn.watching = True
                self._set_system_watcher(True)
            return True, None
        return False, "unknown op"

    def _handle_status_request(self, op: str, request: dict, now: float):
        """Validate strictly, then pass the request to its source (B5)."""
        parsed = parse_request(op, request)
        if isinstance(parsed, str):
            return False, parsed
        source = self._source(SOURCE_OF_OP[op])
        if source is None or not source.available:
            return False, f"{SOURCE_OF_OP[op]} is not available"
        if op == "volume":
            target, percent, step = parsed
            result = source.set_volume(target, now, percent=percent, step=step)
        elif op == "mute":
            result = source.set_mute(parsed[0], parsed[1], now)
        elif op == "bluetooth-power":
            result = source.set_power(parsed, now)
        else:
            result = source.set_wifi(parsed, now)
        self._sync_streams()
        self._flush(now)
        return result

    def _source(self, name):
        for source in self.sources:
            if source.name == name:
                return source
        return None

    def _set_system_watcher(self, add: bool) -> None:
        system = self._source("system")
        if system is None:
            return
        now = self.clock()
        if add:
            system.add_watcher(now)
        else:
            system.remove_watcher(now)
        self._flush(now)


def install_signal_handlers(service: Service) -> None:
    def handler(_signum, _frame):
        service.request_stop()
    signal.signal(signal.SIGTERM, handler)
    signal.signal(signal.SIGINT, handler)
