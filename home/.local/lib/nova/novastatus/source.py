"""Common interface of status sources (B1)."""

import json


class Source:
    """Base class: name, start, stop, current value, change notification.

    Subclasses implement `_read()` returning a dict of fields, or None when the
    source cannot work on this machine. Failures never escape `refresh()`.
    """

    name = "source"

    def __init__(self):
        self.available = False
        self.error = None
        self.fields = {}
        self.next_due = None  # monotonic time of the next refresh, or None
        self._worked = False
        self._listeners = []

    # -- interface ---------------------------------------------------------
    def subscribe(self, callback) -> None:
        self._listeners.append(callback)

    def snapshot(self) -> dict:
        """Current published value of this source."""
        out = {"available": self.available, "error": self.error}
        if self.available:
            out.update(self.fields)
        return out

    def start(self, now: float) -> None:
        try:
            self._start()
        except Exception as exc:  # a broken source must not stop the service
            self._fail(exc)
            self._schedule(now)
            return
        self.refresh(now)

    def stop(self) -> None:
        try:
            self._stop()
        except Exception:
            pass
        self.next_due = None

    def refresh(self, now: float) -> None:
        before = json.dumps(self.snapshot(), sort_keys=True)
        try:
            result = self._read()
        except Exception as exc:
            self._fail(exc)
        else:
            if result is None:
                self.available, self.error, self.fields = False, None, {}
                self._worked = False
            else:
                self.available, self.error, self.fields = True, None, result
                self._worked = True
        self._schedule(now)
        if json.dumps(self.snapshot(), sort_keys=True) != before:
            for callback in list(self._listeners):
                callback(self)

    # -- event waits -------------------------------------------------------
    def event_streams(self):
        """Objects with fileno() the service should wait on."""
        return []

    def on_event(self, stream, now: float) -> None:
        pass

    def on_timer(self, now: float) -> None:
        """The source's `next_due` has passed (default: read again)."""
        self.refresh(now)

    # -- hooks -------------------------------------------------------------
    def interval(self, now: float):
        """Seconds until the next refresh, or None for none."""
        return None

    def _start(self) -> None:
        pass

    def _stop(self) -> None:
        pass

    def _read(self):
        raise NotImplementedError

    # -- internals ---------------------------------------------------------
    def _schedule(self, now: float) -> None:
        try:
            delay = self.interval(now)
        except Exception:
            delay = 30.0
        self.next_due = None if delay is None else now + delay

    def _fail(self, exc: Exception) -> None:
        message = (str(exc) or type(exc).__name__)[:200]
        self.error = message
        if not self._worked:
            self.available = False
            self.fields = {}
