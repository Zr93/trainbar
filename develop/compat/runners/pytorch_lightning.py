"""Tiny offline PyTorch Lightning + TensorBoard compatibility case."""

from __future__ import annotations

import argparse
from pathlib import Path

from _common import list_files, monitor_run, run_case


def train(output_dir: Path):
    import lightning.pytorch as pl
    import torch
    from torch.utils.data import DataLoader, TensorDataset
    from lightning.pytorch.loggers import TensorBoardLogger

    pl.seed_everything(0, workers=False)
    inputs = torch.tensor(
        [
            [1.0, 0.0, 0.5, -1.0],
            [0.0, 1.0, -0.5, 1.0],
            [0.8, 0.2, 0.3, -0.7],
            [0.2, 0.8, -0.3, 0.7],
        ],
        dtype=torch.float32,
    )
    labels = torch.tensor([0, 1, 0, 1], dtype=torch.long)
    loader = DataLoader(TensorDataset(inputs, labels), batch_size=2, shuffle=False)

    class TinyModule(pl.LightningModule):
        def __init__(self, run):
            super().__init__()
            self.run = run
            self.classifier = torch.nn.Linear(4, 2)

        def forward(self, features):
            return self.classifier(features)

        def training_step(self, batch, batch_idx):
            features, target = batch
            logits = self(features)
            loss = torch.nn.functional.cross_entropy(logits, target)
            step = int(self.global_step) + 1
            self.run.update(step, loss=float(loss.detach().item()), reward=-float(loss.detach().item()))
            self.log("train/loss", loss, on_step=True, on_epoch=False, logger=True)
            return loss

        def configure_optimizers(self):
            return torch.optim.SGD(self.parameters(), lr=0.05)

    logger = TensorBoardLogger(
        save_dir=str(output_dir),
        name="tensorboard",
        version="version_0",
        default_hp_metric=False,
    )
    with monitor_run(total=2, name="compat-pytorch-lightning") as run:
        model = TinyModule(run)
        trainer = pl.Trainer(
            accelerator="cpu",
            devices=1,
            max_epochs=1,
            limit_train_batches=2,
            num_sanity_val_steps=0,
            logger=logger,
            enable_checkpointing=False,
            enable_progress_bar=False,
            enable_model_summary=False,
            log_every_n_steps=1,
            deterministic=True,
        )
        trainer.fit(model, train_dataloaders=loader)

    event_files = list_files(Path(logger.log_dir), "events.out.tfevents.*")
    if not event_files:
        raise RuntimeError("PyTorch Lightning produced no TensorBoard event file")
    return {
        "steps": 2,
        "artifacts": {"tensorboard": event_files},
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    return run_case(
        "pytorch_lightning",
        args.output_dir,
        train,
        ["torch", "lightning", "tensorboard"],
    )


if __name__ == "__main__":
    raise SystemExit(main())
