from __future__ import annotations

import unittest

from run_compat import (
    DatagramCapture,
    REQUIRED_EVENT_KEYS,
    validate_events,
)


def event(event_type: str):
    value = {key: None for key in REQUIRED_EVENT_KEYS}
    value.update(
        {
            "version": 1,
            "type": event_type,
            "run_id": "test",
            "pid": 1,
            "metrics": {"loss": 0.25},
            "timestamp": 1.0,
        }
    )
    return value


class HarnessTests(unittest.TestCase):
    def test_valid_start_update_finish_sequence(self):
        result = validate_events([event("start"), event("update"), event("finish")])
        self.assertTrue(result["schema_valid"])
        self.assertEqual(result["types"], {"finish": 1, "start": 1, "update": 1})

    def test_missing_finish_is_not_valid(self):
        result = validate_events([event("start")])
        self.assertFalse(result["schema_valid"])
        self.assertIn("no finish event captured", result["errors"])

    def test_non_finite_metric_is_rejected(self):
        bad = event("finish")
        bad["metrics"] = {"loss": float("nan")}
        result = validate_events([event("start"), bad])
        self.assertFalse(result["schema_valid"])
        self.assertTrue(any("invalid metric" in error for error in result["errors"]))

    def test_boolean_metric_is_rejected(self):
        bad = event("finish")
        bad["metrics"] = {"loss": True}
        result = validate_events([event("start"), bad])
        self.assertFalse(result["schema_valid"])

    def test_capture_and_environment(self):
        capture = DatagramCapture()
        capture.start()
        try:
            self.assertTrue(str(capture.path).endswith("events.sock"))
        finally:
            capture.stop()


if __name__ == "__main__":
    unittest.main()
