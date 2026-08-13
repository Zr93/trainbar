"""Minimal TrainBar SDK example (the training function is illustrative)."""

from __future__ import annotations

import os
import sys

# Let this file run directly from the SDK checkout before installation.
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from trainbar import monitor


def train_one_step(step: int) -> tuple[float, float]:
    # Replace this with the actual training step.
    return 1.0 / (step + 1), step / 10.0


def main() -> None:
    with monitor(total=100, name="demo", unit="step") as run:
        for step in range(100):
            loss, reward = train_one_step(step)
            run.update(step + 1, loss=loss, reward=reward)


if __name__ == "__main__":
    main()
