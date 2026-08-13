"""A tiny, framework-independent TrainBar example."""

from __future__ import annotations

import time

from trainbar import monitor


def train_one_step(step: int) -> float:
    time.sleep(0.02)
    return 1.0 / (step + 1)


def main() -> None:
    total = 100
    with monitor(total=total, name="LLM Training 1", unit="step") as run:
        for step in range(total):
            loss = train_one_step(step)
            run.update(step + 1, loss=loss)


if __name__ == "__main__":
    main()
