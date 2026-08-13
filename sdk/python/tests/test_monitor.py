from __future__ import annotations

import json
import os
import socket
import tempfile
import time
import unittest
from unittest.mock import patch

from trainbar import monitor

class MonitorTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tempdir = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.tempdir.name, "trainbar.sock")
        self.server = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self.server.bind(self.path)
        self.server.settimeout(0.05)

    def tearDown(self) -> None:
        self.server.close()
        self.tempdir.cleanup()

    def _receive(self, predicate=None, timeout=1.0):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            try:
                payload = self.server.recv(64 * 1024)
            except socket.timeout:
                continue
            event = json.loads(payload.decode("utf-8"))
            if predicate is None or predicate(event):
                return event
        self.fail("timed out waiting for TrainBar event")

    def test_start_update_finish_and_metric_filtering(self) -> None:
        run = monitor(
            total=10,
            name="unit-test",
            unit="step",
            socket_path=self.path,
            heartbeat_interval=0.02,
        )
        start = self._receive(lambda event: event["type"] == "start")
        run.update(
            3,
            loss=0.5,
            reward=2,
            boolean=True,
            nan=float("nan"),
            infinity=float("inf"),
            text="ignored",
        )
        update = self._receive(lambda event: event["type"] == "update")
        run.finish()
        finish = self._receive(lambda event: event["type"] == "finish")

        expected_keys = {
            "version",
            "type",
            "run_id",
            "pid",
            "parent_pid",
            "name",
            "step",
            "total",
            "unit",
            "speed_per_second",
            "metrics",
            "status",
            "message",
            "timestamp",
        }
        self.assertEqual(set(start), expected_keys)
        self.assertEqual(start["version"], 1)
        self.assertEqual(start["status"], "running")
        self.assertEqual(start["step"], None)
        self.assertEqual(update["step"], 3.0)
        self.assertEqual(update["metrics"], {"loss": 0.5, "reward": 2.0})
        self.assertEqual(finish["status"], "completed")
        self.assertEqual(finish["step"], 3.0)
        self.assertEqual(finish["run_id"], start["run_id"])

    def test_environment_socket_override(self) -> None:
        with patch.dict(os.environ, {"TRAINBAR_SOCKET": self.path}):
            run = monitor(total=1, heartbeat_interval=0.02)
        self.assertEqual(self._receive(lambda event: event["type"] == "start")["total"], 1.0)
        run.finish()
        self._receive(lambda event: event["type"] == "finish")

    def test_missing_listener_never_raises(self) -> None:
        missing = os.path.join(self.tempdir.name, "missing.sock")
        run = monitor(total=2, socket_path=missing, heartbeat_interval=0.01)
        run.update(1, loss=1.0)
        time.sleep(0.03)
        run.finish()
        with monitor(total=1, socket_path=missing, heartbeat_interval=0.01) as nested:
            nested.update(1, reward=1.0)

    def test_context_manager_reports_failure_and_propagates(self) -> None:
        with self.assertRaises(RuntimeError):
            with monitor(total=1, socket_path=self.path, heartbeat_interval=0.02) as run:
                self._receive(lambda event: event["type"] == "start")
                run.update(1)
                raise RuntimeError("training failed")
        finish = self._receive(lambda event: event["type"] == "finish")
        self.assertEqual(finish["status"], "failed")
        self.assertEqual(finish["message"], "training failed")

    def test_heartbeat_is_rate_limited(self) -> None:
        run = monitor(total=100, socket_path=self.path)
        self._receive(lambda event: event["type"] == "start")
        for step in range(20):
            run.update(step + 1, loss=step)
        time.sleep(1.15)
        run.finish()
        updates = []
        finish = None
        deadline = time.monotonic() + 0.2
        while time.monotonic() < deadline:
            try:
                event = self.server.recv(64 * 1024)
            except socket.timeout:
                continue
            parsed = json.loads(event.decode("utf-8"))
            if parsed["type"] == "update":
                updates.append(parsed)
            elif parsed["type"] == "finish":
                finish = parsed
                break
        if finish is None:
            finish = self._receive(lambda event: event["type"] == "finish", timeout=0.2)
        self.assertLessEqual(len(updates), 2)
        self.assertEqual(finish["status"], "completed")
        self.assertEqual(run.heartbeat_interval, 1.0)


if __name__ == "__main__":
    unittest.main()
