"""Small, best-effort client for the TrainBar local monitor.

The monitor deliberately has no dependency on the TrainBar application.  A
training process can therefore keep running when the app is closed, restarted,
or not installed at all.  Updates are coalesced in memory and a daemon thread
publishes the latest snapshot at a bounded rate.
"""

from __future__ import annotations

import json
import math
import numbers
import os
import socket
import threading
import time
import uuid
from typing import Any, Dict, Mapping, Optional


DEFAULT_SOCKET_PATH = os.path.expanduser(
    "~/Library/Application Support/TrainBar/trainbar.sock"
)
_VERSION = 1


def _finite_number(value: Any) -> Optional[float]:
    """Return a finite real number as ``float`` or ``None``.

    ``bool`` is intentionally excluded even though it subclasses ``int``.
    Conversion is guarded because user-defined numeric objects can raise from
    ``float(value)``; a monitoring client must never surface that failure.
    """

    if isinstance(value, bool) or not isinstance(value, numbers.Number):
        return None
    try:
        number = float(value)
    except BaseException:
        return None
    return number if math.isfinite(number) else None


def _metrics(values: Mapping[str, Any]) -> Dict[str, float]:
    """Keep only finite real-valued metric keyword arguments."""

    result: Dict[str, float] = {}
    for key, value in values.items():
        number = _finite_number(value)
        if number is not None:
            # ``**kwargs`` always gives string keys.  The explicit conversion
            # also keeps this helper safe when called internally with a dict.
            try:
                result[str(key)] = number
            except Exception:
                continue
    return result


def _safe_text(value: Any, default: Optional[str] = None) -> Optional[str]:
    if value is None:
        return default
    try:
        return str(value)
    except BaseException:
        return default


class MonitorRun:
    """A single training run reported to a local TrainBar instance.

    The object is intentionally forgiving: all transport and serialization
    errors are swallowed, while user code remains responsible for its own
    training exceptions.  ``update`` only updates a locked in-memory snapshot;
    a daemon heartbeat thread sends that snapshot no more than once per
    ``heartbeat_interval`` seconds.
    """

    def __init__(
        self,
        total: Any = None,
        name: Any = None,
        unit: Any = "step",
        *,
        heartbeat_interval: Any = 1.0,
        socket_path: Optional[str] = None,
    ) -> None:
        self.run_id = str(uuid.uuid4())
        self.pid = os.getpid()
        try:
            self.parent_pid: Optional[int] = os.getppid()
        except (AttributeError, OSError):
            self.parent_pid = None

        self.name = _safe_text(name)
        self.total = _finite_number(total)
        self.unit = _safe_text(unit, "step") or "step"
        environment_socket = os.environ.get("TRAINBAR_SOCKET")
        raw_socket_path = socket_path or environment_socket or DEFAULT_SOCKET_PATH
        try:
            self.socket_path = os.path.expanduser(raw_socket_path)
        except BaseException:
            self.socket_path = DEFAULT_SOCKET_PATH
        self._destination = self.socket_path

        try:
            interval = float(heartbeat_interval)
        except BaseException:
            interval = 1.0
        # A daemon heartbeat is never allowed to become a busy loop.  The
        # default remains 1 Hz; a shorter interval is useful for local tests or
        # applications that explicitly opt into a more responsive display.
        self.heartbeat_interval = max(0.01, interval) if math.isfinite(interval) else 1.0

        self._lock = threading.Lock()
        self._stop_event = threading.Event()
        self._finished = False
        self._step: Optional[float] = None
        self._speed_per_second: Optional[float] = None
        self._metric_values: Dict[str, float] = {}
        self._last_step: Optional[float] = None
        self._last_step_time: Optional[float] = None
        self._status = "running"
        self._message: Optional[str] = None
        self._socket_lock = threading.Lock()
        self._socket: Optional[socket.socket] = None

        # Start is sent synchronously so consumers can immediately discover a
        # run.  Failure is intentionally ignored by ``_send``.
        self._send_event("start")
        self._heartbeat_thread = threading.Thread(
            target=self._heartbeat_loop,
            name="trainbar-heartbeat",
            daemon=True,
        )
        self._heartbeat_thread.start()

    def update(self, step: Any, **metrics: Any) -> "MonitorRun":
        """Record the newest step and finite numeric metrics.

        The method returns ``self`` for convenient chaining.  Invalid step or
        metric values are ignored.  No socket operation is performed here.
        """

        try:
            new_step = _finite_number(step)
            clean_metrics = _metrics(metrics)
            now = time.monotonic()
            with self._lock:
                if self._finished:
                    return self
                if new_step is not None:
                    if self._last_step is not None and self._last_step_time is not None:
                        elapsed = now - self._last_step_time
                        delta = new_step - self._last_step
                        if elapsed > 0 and math.isfinite(delta):
                            speed = delta / elapsed
                            if math.isfinite(speed):
                                self._speed_per_second = speed
                    self._step = new_step
                    self._last_step = new_step
                    self._last_step_time = now
                # A call with no valid metrics leaves the previous snapshot
                # intact, which makes occasional partial updates predictable.
                if clean_metrics:
                    self._metric_values.update(clean_metrics)
        except BaseException:
            # Monitoring must not be able to interrupt a training loop, even if
            # a user-provided numeric object behaves unexpectedly.
            pass
        return self

    def finish(self, status: str = "completed", message: Any = None) -> "MonitorRun":
        """Publish a final event and stop the heartbeat thread.

        ``finish`` is idempotent.  ``status`` and ``message`` are treated as
        display metadata and never affect transport error handling.
        """

        try:
            with self._lock:
                if self._finished:
                    return self
                self._finished = True
                self._status = _safe_text(status, "completed") or "completed"
                self._message = _safe_text(message)
            self._stop_event.set()
            thread = getattr(self, "_heartbeat_thread", None)
            if thread is not None and thread is not threading.current_thread():
                thread.join(timeout=max(0.1, min(self.heartbeat_interval + 0.1, 2.0)))
            self._send_event("finish")
        except BaseException:
            # The final event is best effort.  Do not mask a caller's training
            # exception or turn an absent TrainBar app into a fatal error.
            pass
        finally:
            self._close_socket()
        return self

    close = finish

    def __enter__(self) -> "MonitorRun":
        return self

    def __exit__(self, exc_type: Any, exc_value: Any, traceback: Any) -> bool:
        if exc_type is None:
            self.finish()
        else:
            try:
                interrupted = issubclass(exc_type, (KeyboardInterrupt, SystemExit))
            except (TypeError, ValueError):
                interrupted = False
            self.finish(status="interrupted" if interrupted else "failed", message=exc_value)
        # Training exceptions remain visible to the caller.
        return False

    def _heartbeat_loop(self) -> None:
        while True:
            try:
                if self._stop_event.wait(self.heartbeat_interval):
                    return
                with self._lock:
                    if self._finished:
                        return
                self._send_event("update")
            except BaseException:
                # A heartbeat failure only disables that iteration.  Continue
                # trying so a restarted TrainBar app can be discovered later.
                continue

    def _snapshot(self) -> Dict[str, Any]:
        with self._lock:
            metrics = dict(self._metric_values)
            return {
                "version": _VERSION,
                "type": "update",
                "run_id": self.run_id,
                "pid": self.pid,
                "parent_pid": self.parent_pid,
                "name": self.name,
                "step": self._step,
                "total": self.total,
                "unit": self.unit,
                "speed_per_second": self._speed_per_second,
                "metrics": metrics,
                "status": self._status,
                "message": self._message,
                "timestamp": time.time(),
            }

    def _event(self, event_type: str) -> Dict[str, Any]:
        event = self._snapshot()
        event["type"] = event_type
        return event

    def _send_event(self, event_type: str) -> None:
        try:
            payload = json.dumps(
                self._event(event_type),
                separators=(",", ":"),
                allow_nan=False,
            ).encode("utf-8")
        except BaseException:
            return

        with self._socket_lock:
            try:
                sock = self._socket
                if sock is None:
                    sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
                    sock.setblocking(False)
                    self._socket = sock
                sock.sendto(payload, self._destination)
            except BaseException:
                # ENOENT, ECONNREFUSED, ENOBUFS and over-sized datagrams are all
                # expected in a best-effort local monitor.  Drop silently and
                # reset the socket so a later event can retry after app restart.
                self._close_socket_locked()

    def _close_socket(self) -> None:
        with self._socket_lock:
            self._close_socket_locked()

    def _close_socket_locked(self) -> None:
        sock = self._socket
        self._socket = None
        if sock is not None:
            try:
                sock.close()
            except BaseException:
                pass


def monitor(
    total: Any = None,
    name: Any = None,
    unit: Any = "step",
    *,
    heartbeat_interval: Any = 1.0,
    socket_path: Optional[str] = None,
) -> MonitorRun:
    """Create a best-effort TrainBar run monitor.

    macOS uses a local Unix datagram. ``TRAINBAR_SOCKET`` or ``socket_path``
    overrides the destination for local testing.
    Extra keyword arguments are intentionally rejected so configuration typos
    remain visible to the caller.
    """

    return MonitorRun(
        total=total,
        name=name,
        unit=unit,
        heartbeat_interval=heartbeat_interval,
        socket_path=socket_path,
    )


__all__ = [
    "DEFAULT_SOCKET_PATH",
    "MonitorRun",
    "monitor",
]
