"""Tiny native PyTorch + TensorBoard compatibility case."""

from __future__ import annotations

import argparse
import random
from pathlib import Path

from _common import list_files, monitor_run, run_case


def train(output_dir: Path):
    import torch
    from torch.utils.tensorboard import SummaryWriter

    random.seed(0)
    torch.manual_seed(0)
    log_dir = output_dir / "tensorboard"
    writer = SummaryWriter(log_dir=str(log_dir), flush_secs=1)
    model = torch.nn.Linear(4, 2)
    optimizer = torch.optim.SGD(model.parameters(), lr=0.05)
    inputs = torch.tensor(
        [[1.0, 0.0, 0.5, -1.0], [0.0, 1.0, -0.5, 1.0]], dtype=torch.float32
    )
    labels = torch.tensor([0, 1], dtype=torch.long)
    losses = []

    try:
        with monitor_run(total=3, name="compat-pytorch-tensorboard") as run:
            for step in range(1, 4):
                optimizer.zero_grad()
                logits = model(inputs)
                loss = torch.nn.functional.cross_entropy(logits, labels)
                loss.backward()
                optimizer.step()
                value = float(loss.detach().item())
                losses.append(value)
                writer.add_scalar("train/loss", value, step)
                writer.add_scalar("train/reward", -value, step)
                run.update(step, loss=value, reward=-value)
    finally:
        writer.flush()
        writer.close()

    event_files = list_files(log_dir, "events.out.tfevents.*")
    if not event_files:
        raise RuntimeError("PyTorch SummaryWriter produced no TensorBoard event file")
    return {
        "steps": 3,
        "final_loss": losses[-1],
        "artifacts": {"tensorboard": event_files},
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    return run_case(
        "pytorch_tensorboard",
        args.output_dir,
        train,
        ["torch", "tensorboard"],
    )


if __name__ == "__main__":
    raise SystemExit(main())
