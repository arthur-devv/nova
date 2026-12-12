"""Base for sources fed by one event stream (B1-B4, B8): debounce and back-off."""

import subprocess

from .source import Source
from .util import ExecDisabled

BACKOFF_MIN = 5.0
BACKOFF_MAX = 60.0
STABLE_AFTER = 30.0  # a stream that lived this long resets the back-off


class Missing(Exception):
    """The command is not installed (or execution is disabled)."""


class SourceError(Exception):
    """Failure with a fixed message that is safe to publish (no user data)."""


class EventSource(Source):
    """Adds to Source: one restartable event stream, a debounced refresh and
    extra wake-up deadlines. Subclasses implement `open_stream()` (or leave
    it returning None), `_read_data()` and `interval()`."""

    debounce = 0.0

    def __init__(self, runner=None):
        super().__init__()
        self.runner = runner
        self._stream = None
        self._opened_at = None
        self._retry_due = None
        self._delay = BACKOFF_MIN
        self._pending_due = None
        self._interval_due = None

    # -- to implement ------------------------------------------------------
    def open_stream(self):
        """Start the event stream; None when this source has none."""
        return None

    def wants_event(self, data: bytes, now: float) -> bool:
        """Digest stream bytes; True when a (debounced) read is needed."""
        return True

    def _read_data(self):
        raise NotImplementedError

    # -- helpers for subclasses --------------------------------------------
    def _run(self, argv, timeout: float = 3.0):
        if self.runner is None:
            raise Missing()
        try:
            return self.runner.run(argv, timeout=timeout)
        except (FileNotFoundError, PermissionError, ExecDisabled):
            raise Missing()

    @property
    def stream_up(self) -> bool:
        return self._stream is not None

    # -- Source interface --------------------------------------------------
    def start(self, now: float) -> None:
        self._try_open(now)
        super().start(now)

    def _stop(self) -> None:
        self._close_stream()
        self._retry_due = self._pending_due = None

    def event_streams(self):
        return [self._stream] if self._stream is not None else []

    def on_event(self, stream, now: float) -> None:
        if stream is not self._stream:
            return
        try:
            data = stream.read()
        except OSError:
            data = b""
        if data is None:  # spurious wake-up
            return
        if data == b"":
            self._stream_ended(now)
            return
        try:
            wanted = self.wants_event(data, now)
        except Exception:
            wanted = False
        if wanted and self._pending_due is None:
            self._pending_due = now + self.debounce
            self._schedule(now)

    def on_timer(self, now: float) -> None:
        reread = self._interval_due is not None and self._interval_due <= now
        if self._retry_due is not None and self._retry_due <= now:
            self._retry_due = None
            reread = self._try_open(now) or reread
        if self._pending_due is not None and self._pending_due <= now:
            reread = True
        if reread:
            self.refresh(now)
        else:
            self._schedule(now)

    def refresh(self, now: float) -> None:
        self._pending_due = None
        self._interval_due = None
        super().refresh(now)

    def _read(self):
        try:
            return self._read_data()
        except Missing:
            return None
        except SourceError:
            raise
        except subprocess.TimeoutExpired:
            raise SourceError("command timed out")
        except Exception:  # keep user data out of published messages
            raise SourceError("unexpected output")

    def _schedule(self, now: float) -> None:
        if self._interval_due is None:
            try:
                delay = self.interval(now)
            except Exception:
                delay = 30.0
            if delay is not None:
                self._interval_due = now + delay
        due = [d for d in (self._interval_due, self._pending_due, self._retry_due)
               if d is not None]
        self.next_due = min(due) if due else None

    # -- stream life cycle -------------------------------------------------
    def _try_open(self, now: float) -> bool:
        if self._stream is not None:
            return False
        try:
            stream = self.open_stream()
        except Exception:
            self._back_off(now)
            return False
        if stream is None:
            return False
        self._stream, self._opened_at = stream, now
        return True

    def _back_off(self, now: float) -> None:
        self._retry_due = now + self._delay
        self._delay = min(self._delay * 2, BACKOFF_MAX)

    def _close_stream(self) -> None:
        stream, self._stream = self._stream, None
        if stream is not None:
            try:
                stream.close()
            except Exception:
                pass

    def _stream_ended(self, now: float) -> None:
        if self._opened_at is not None and now - self._opened_at >= STABLE_AFTER:
            self._delay = BACKOFF_MIN
        self._close_stream()
        self._back_off(now)
        self._schedule(now)
