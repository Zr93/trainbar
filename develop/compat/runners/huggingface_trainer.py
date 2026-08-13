"""Offline Hugging Face ``Trainer`` case with a locally defined tiny model."""

from __future__ import annotations

import argparse
import random
from pathlib import Path

from _common import finite_metric, list_files, monitor_run, run_case


def train(output_dir: Path):
    import torch
    from torch.utils.data import Dataset
    from transformers import (
        PreTrainedModel,
        PretrainedConfig,
        Trainer,
        TrainerCallback,
        TrainingArguments,
    )
    from transformers.modeling_outputs import SequenceClassifierOutput

    random.seed(0)
    torch.manual_seed(0)

    class TinyConfig(PretrainedConfig):
        model_type = "trainbar-compat-tiny"

        def __init__(self, hidden_size=4, num_labels=2, **kwargs):
            super().__init__(**kwargs)
            self.hidden_size = hidden_size
            self.num_labels = num_labels

    class TinyClassifier(PreTrainedModel):
        config_class = TinyConfig

        def __init__(self, config):
            super().__init__(config)
            self.classifier = torch.nn.Linear(config.hidden_size, config.num_labels)
            self.post_init()

        def forward(self, input_values=None, labels=None, **kwargs):
            logits = self.classifier(input_values.float())
            loss = None
            if labels is not None:
                loss = torch.nn.functional.cross_entropy(logits, labels)
            return SequenceClassifierOutput(loss=loss, logits=logits)

    class TinyDataset(Dataset):
        def __init__(self):
            self.inputs = torch.tensor(
                [
                    [1.0, 0.0, 0.5, -1.0],
                    [0.0, 1.0, -0.5, 1.0],
                    [0.8, 0.2, 0.3, -0.7],
                    [0.2, 0.8, -0.3, 0.7],
                ],
                dtype=torch.float32,
            )
            self.labels = torch.tensor([0, 1, 0, 1], dtype=torch.long)

        def __len__(self):
            return len(self.labels)

        def __getitem__(self, index):
            return {"input_values": self.inputs[index], "labels": self.labels[index]}

    class TrainBarCallback(TrainerCallback):
        def __init__(self, run):
            self.run = run

        def on_step_end(self, args, state, control, **kwargs):
            self.run.update(int(state.global_step))
            return control

        def on_log(self, args, state, control, logs=None, **kwargs):
            values = {}
            for key, value in (logs or {}).items():
                number = finite_metric(value)
                if number is not None:
                    values[key.replace("/", "_")] = number
            if values:
                self.run.update(int(state.global_step), **values)
            return control

    log_dir = output_dir / "tensorboard"
    training_args = TrainingArguments(
        output_dir=str(output_dir / "checkpoints"),
        logging_dir=str(log_dir),
        per_device_train_batch_size=2,
        max_steps=2,
        logging_strategy="steps",
        logging_steps=1,
        save_strategy="no",
        report_to=["tensorboard"],
        disable_tqdm=True,
        no_cuda=True,
        remove_unused_columns=False,
        seed=0,
        data_seed=0,
    )
    model = TinyClassifier(TinyConfig())
    dataset = TinyDataset()
    with monitor_run(total=2, name="compat-huggingface-trainer") as run:
        trainer = Trainer(
            model=model,
            args=training_args,
            train_dataset=dataset,
            callbacks=[TrainBarCallback(run)],
        )
        result = trainer.train()

    event_files = list_files(log_dir, "events.out.tfevents.*")
    if not event_files:
        raise RuntimeError("Transformers Trainer produced no TensorBoard event file")
    return {
        "steps": 2,
        "train_metrics": {
            key: value
            for key, value in result.metrics.items()
            if isinstance(value, (int, float))
        },
        "artifacts": {"tensorboard": event_files},
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    return run_case(
        "huggingface_trainer",
        args.output_dir,
        train,
        ["torch", "transformers", "accelerate", "tensorboard"],
    )


if __name__ == "__main__":
    raise SystemExit(main())
