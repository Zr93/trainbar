"""Shared helpers for the isolated TrainBar compatibility runners."""

from __future__ import annotations

import importlib
import json
import os
import platform
import sys
import time
import traceback
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Dict, Iterable, Mapping, Optional


COMPAT_ROOT = Path(__file__).resolve().parents[1]
TRAINBAR_ROOT = COMPAT_ROOT.parents[1]
SDK_ROOT = TRAINBAR_ROOT / "sdk" / "python"
if str(SDK_ROOT) not in sys.path:
    # Read-only import of the existing SDK; this compatibility harness never
    # edits or installs files into sdk/python.
    sys.path.insert(0, str(SDK_ROOT))


def set_offline_environment() -> None:
    """Prevent framework helpers from reaching model/data hubs."""

    values = {
        "HF_DATASETS_OFFLINE": "1",
        "HF_HUB_OFFLINE": "1",
        "TRANSFORMERS_OFFLINE": "1",
        "TOKENIZERS_PARALLELISM": "false",
        "OMP_NUM_THREADS": "1",
        "MKL_NUM_THREADS": "1",
    }
    for key, value in values.items():
        os.environ.setdefault(key, value)


set_offline_environment()


def package_versions(packages: Iterable[str]) -> Dict[str, Optional[str]]:
    versions: Dict[str, Optional[str]] = {}
    for package in packages:
        try:
            module = importlib.import_module(package)
            versions[package] = getattr(module, "__version__", None)
        except Exception as exc:
            versions[package] = "<unavailable: %s>" % type(exc).__name__
    return versions


def finite_metric(value: Any) -> Optional[float]:
    try:
        number = float(value)
    except (TypeError, ValueError, OverflowError):
        return None
    if number != number or number in (float("inf"), float("-inf")):
        return None
    return number


def monitor_run(total: int, name: str):
    """Construct the existing SDK monitor with a fast test heartbeat."""

    from trainbar import monitor

    return monitor(total=total, name=name, unit="step", heartbeat_interval=0.01)


def list_files(root: Path, pattern: str = "*") -> list[str]:
    if not root.exists():
        return []
    return sorted(
        str(path.relative_to(root))
        for path in root.rglob(pattern)
        if path.is_file()
    )


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def write_json(path: Path, value: Mapping[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(value, indent=2, sort_keys=True, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def run_case(
    framework: str,
    output_dir: Path,
    body: Callable[[Path], Mapping[str, Any]],
    packages: Iterable[str],
) -> int:
    """Run one case and always write a machine-readable result.json."""

    output_dir.mkdir(parents=True, exist_ok=True)
    started = time.perf_counter()
    result: Dict[str, Any] = {
        "schema_version": 1,
        "framework": framework,
        "status": "failed",
        "started_at": utc_now(),
        "python": sys.version.split()[0],
        "platform": "%s-%s" % (platform.system(), platform.machine()),
        "packages": package_versions(packages),
        "offline": True,
        "output_dir": str(output_dir),
    }
    try:
        details = dict(body(output_dir))
        result.update(details)
        result["status"] = "passed"
    except ModuleNotFoundError as exc:
        result.update(
            {
                "status": "blocked",
                "error_type": type(exc).__name__,
                "error": str(exc),
            }
        )
    except ImportError as exc:
        result.update(
            {
                "status": "blocked",
                "error_type": type(exc).__name__,
                "error": str(exc),
            }
        )
    except Exception as exc:
        result.update(
            {
                "status": "failed",
                "error_type": type(exc).__name__,
                "error": str(exc),
                "traceback": traceback.format_exc(),
            }
        )
    result["finished_at"] = utc_now()
    result["duration_seconds"] = round(time.perf_counter() - started, 6)
    write_json(output_dir / "result.json", result)
    print(json.dumps(result, sort_keys=True))
    return 0 if result["status"] == "passed" else 1
