"""Small, non-gating hot-path benchmark for ``MonitorRun.update``."""

from __future__ import annotations

import argparse
import os
import sys
import time


# Allow ``python benchmarks/benchmark_monitor.py`` from sdk/python without an
# editable install.
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from trainbar import monitor  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--updates", type=int, default=100_000)
    args = parser.parse_args()

    run = monitor(total=args.updates, name="benchmark", heartbeat_interval=60.0)
    started = time.perf_counter()
    for step in range(args.updates):
        run.update(step + 1, loss=1.0 / (step + 1), reward=step)
    elapsed = time.perf_counter() - started
    run.finish()
    print(
        f"{args.updates} updates in {elapsed:.6f}s "
        f"({args.updates / elapsed:,.0f} updates/s)"
    )


if __name__ == "__main__":
    main()
