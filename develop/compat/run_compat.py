"""Run the four tiny/offline framework compatibility cases.

Each case runs in a subprocess so one framework's global state cannot mask a
failure in another.  The parent process captures the TrainBar Unix datagrams,
validates the MonitorEvent shape, and writes JSON plus Markdown summaries.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional


COMPAT_ROOT = Path(__file__).resolve().parent
REQUIRED_EVENT_KEYS = {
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
CASES = {
    "pytorch_tensorboard": COMPAT_ROOT / "runners" / "pytorch_tensorboard.py",
    "huggingface_trainer": COMPAT_ROOT / "runners" / "huggingface_trainer.py",
    "pytorch_lightning": COMPAT_ROOT / "runners" / "pytorch_lightning.py",
    "stable_baselines3": COMPAT_ROOT / "runners" / "sb3.py",
}


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


class DatagramCapture:
    def __init__(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="trainbar-compat-")
        self.path = Path(self._tmp.name) / "events.sock"
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self.socket.bind(str(self.path))
        self.socket.settimeout(0.05)
        self.events: List[Dict[str, Any]] = []
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._drain, daemon=True)
        self._started = False

    def start(self) -> None:
        if self._started:
            return
        self._started = True
        self._thread.start()

    def _drain(self) -> None:
        while not self._stop.is_set():
            try:
                payload = self.socket.recv(128 * 1024)
            except socket.timeout:
                continue
            except OSError:
                return
            try:
                event = json.loads(payload.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                continue
            if isinstance(event, dict):
                self.events.append(event)

    def stop(self) -> None:
        self._stop.set()
        try:
            self.socket.close()
        except OSError:
            pass
        if self._started:
            self._thread.join(timeout=1.0)
        self._tmp.cleanup()


def finite(value: Any) -> bool:
    if isinstance(value, bool):
        return False
    try:
        number = float(value)
    except (TypeError, ValueError, OverflowError):
        return False
    return number == number and abs(number) != float("inf")


def validate_events(events: Iterable[Dict[str, Any]]) -> Dict[str, Any]:
    events = list(events)
    errors: List[str] = []
    types = Counter(str(event.get("type")) for event in events)
    for index, event in enumerate(events):
        missing = sorted(REQUIRED_EVENT_KEYS.difference(event))
        if missing:
            errors.append("event %d missing %s" % (index, ",".join(missing)))
        if event.get("version") != 1:
            errors.append("event %d has version %r" % (index, event.get("version")))
        metrics = event.get("metrics")
        if metrics is not None:
            if not isinstance(metrics, dict):
                errors.append("event %d metrics is not an object" % index)
            else:
                for key, value in metrics.items():
                    if not isinstance(key, str) or not finite(value):
                        errors.append("event %d has invalid metric %r" % (index, key))
        if not finite(event.get("timestamp")):
            errors.append("event %d has invalid timestamp" % index)
    has_start = types.get("start", 0) > 0
    has_finish = types.get("finish", 0) > 0
    if not has_start:
        errors.append("no start event captured")
    if not has_finish:
        errors.append("no finish event captured")
    return {
        "count": len(events),
        "types": dict(sorted(types.items())),
        "has_start": has_start,
        "has_finish": has_finish,
        "has_update": types.get("update", 0) > 0,
        "schema_valid": not errors,
        "errors": errors,
    }


def resolve_python(explicit: Optional[str]) -> str:
    if explicit:
        return explicit
    candidates = [
        COMPAT_ROOT / ".venv39" / "bin" / "python",
        COMPAT_ROOT / ".venv" / "bin" / "python",
    ]
    for candidate in candidates:
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)
    for name in ("python3.12", "python3.11", "python3"):
        found = shutil.which(name)
        if found:
            return found
    return sys.executable


def child_result(case_dir: Path) -> Dict[str, Any]:
    path = case_dir / "result.json"
    if not path.is_file():
        return {"status": "failed", "error": "runner did not write result.json"}
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return {"status": "failed", "error": "invalid result.json: %s" % exc}
    return value if isinstance(value, dict) else {"status": "failed", "error": "result is not an object"}


def run_case(case: str, python: str, output_root: Path, timeout: float) -> Dict[str, Any]:
    case_dir = output_root / case
    case_dir.mkdir(parents=True, exist_ok=True)
    capture = DatagramCapture()
    capture.start()
    env = os.environ.copy()
    env.update(
        {
            "HF_DATASETS_OFFLINE": "1",
            "HF_HUB_OFFLINE": "1",
            "TRANSFORMERS_OFFLINE": "1",
            "TOKENIZERS_PARALLELISM": "false",
            "OMP_NUM_THREADS": "1",
            "MKL_NUM_THREADS": "1",
        }
    )
    env["TRAINBAR_SOCKET"] = str(capture.path)
    sdk_root = str(COMPAT_ROOT.parents[1] / "sdk" / "python")
    env["PYTHONPATH"] = sdk_root + os.pathsep + env.get("PYTHONPATH", "")
    started = time.perf_counter()
    process: Optional[subprocess.Popen[str]] = None
    stdout = ""
    stderr = ""
    timed_out = False
    try:
        process = subprocess.Popen(
            [python, str(CASES[case]), "--output-dir", str(case_dir)],
            cwd=str(COMPAT_ROOT),
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            stdout, stderr = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            process.kill()
            stdout, stderr = process.communicate()
    except OSError as exc:
        stderr = str(exc)
    finally:
        # Give the receiver a short scheduling window for the final datagram.
        time.sleep(0.05)
        capture.stop()

    result = child_result(case_dir)
    monitor = validate_events(capture.events)
    result.update(
        {
            "case": case,
            "exit_code": process.returncode if process is not None else None,
            "timed_out": timed_out,
            "duration_seconds": round(time.perf_counter() - started, 6),
            "stdout_tail": stdout[-4000:],
            "stderr_tail": stderr[-4000:],
            "transport": "unix",
            "monitor_events": monitor,
        }
    )
    if timed_out:
        result["status"] = "failed"
        result["error"] = "runner timed out after %.1fs" % timeout
    elif process is None or process.returncode not in (0, None):
        if result.get("status") not in ("blocked",):
            result["status"] = "failed"
    elif result.get("status") == "passed" and not monitor["schema_valid"]:
        result["status"] = "failed"
        result["error"] = "MonitorEvent validation failed"
    return result


def render_markdown(summary: Dict[str, Any]) -> str:
    lines = [
        "# TrainBar compatibility result",
        "",
        "- Generated: `%s`" % summary["finished_at"],
        "- Python: `%s`" % summary["python"],
        "- Platform: `%s`" % summary["platform"],
        "",
        "| Case | Status | Duration (s) | TensorBoard files | Monitor events | Notes |",
        "| --- | --- | ---: | ---: | ---: | --- |",
    ]
    for result in summary["cases"]:
        monitor = result.get("monitor_events", {})
        artifacts = result.get("artifacts", {})
        tensorboard = len(artifacts.get("tensorboard", [])) if isinstance(artifacts, dict) else 0
        notes = result.get("error", "") or ", ".join(monitor.get("errors", []))
        notes = str(notes).replace("|", "\\|").replace("\n", " ")
        lines.append(
            "| %s | **%s** | %.3f | %d | %d | %s |"
            % (
                result.get("case", "?"),
                result.get("status", "?").upper(),
                float(result.get("duration_seconds", 0)),
                tensorboard,
                int(monitor.get("count", 0)),
                notes,
            )
        )
    lines.extend(["", "Machine-readable details are in `summary.json`.", ""])
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--python", help="Python executable for child runners")
    parser.add_argument("--output-root", type=Path)
    parser.add_argument("--case", action="append", choices=sorted(CASES))
    parser.add_argument("--timeout", type=float, default=120.0)
    parser.add_argument("--strict", action="store_true", help="fail if any case is not passed")
    args = parser.parse_args()

    python = resolve_python(args.python)
    output_root = args.output_root
    if output_root is None:
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        output_root = COMPAT_ROOT / "results" / stamp
    output_root.mkdir(parents=True, exist_ok=True)
    selected = args.case or list(CASES)
    started_at = utc_now()
    cases = [run_case(case, python, output_root, args.timeout) for case in selected]
    summary = {
        "schema_version": 1,
        "started_at": started_at,
        "finished_at": utc_now(),
        "python": python,
        "python_version": subprocess.check_output(
            [python, "--version"], stderr=subprocess.STDOUT, text=True
        ).strip(),
        "platform": "%s-%s" % (platform.system(), platform.machine()),
        "offline": True,
        "output_root": str(output_root),
        "cases": cases,
        "counts": dict(Counter(case.get("status", "failed") for case in cases)),
    }
    (output_root / "summary.json").write_text(
        json.dumps(summary, indent=2, sort_keys=True, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    (output_root / "summary.md").write_text(render_markdown(summary), encoding="utf-8")
    print(json.dumps(summary, indent=2, sort_keys=True))
    if args.strict and any(case.get("status") != "passed" for case in cases):
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
