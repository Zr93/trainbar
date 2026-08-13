# Compatibility

## macOS application

- Release target: Apple Silicon, macOS 14 or newer.
- Intel Macs are not included in the v0.1 binary release.
- GPU utilization and numeric temperature are optional. Unsupported sensors display `—`.
- TrainBar is currently local-only; remote-server monitoring is on the roadmap.

## Discovery

Built-in process hints include `python`, `torchrun`, `accelerate launch`, `deepspeed`, and Ray workers. Common total arguments include:

```text
--max-steps / --max_steps
--total-steps / --total_steps
--total-timesteps / --total_timesteps
--num-train-epochs / --num_train_epochs
--epochs
--total-episodes / --total_episodes
--episodes
```

Common TensorBoard-directory arguments include:

```text
--log-dir / --log_dir
--logging-dir / --logging_dir
--tensorboard-log / --tensorboard_log
--default-root-dir / --default_root_dir
```

Custom regular-expression adapters cover other commands without changing Swift source.

## Validated library paths

The local compatibility harness exercises tiny CPU-only jobs for:

| Library path | Visibility tested |
|---|---|
| PyTorch `SummaryWriter` | TensorBoard scalar parsing and SDK lifecycle |
| Hugging Face `transformers.Trainer` | TensorBoard scalar parsing and SDK lifecycle |
| PyTorch Lightning + `TensorBoardLogger` | TensorBoard scalar parsing and SDK lifecycle |
| Stable-Baselines3 PPO | TensorBoard scalar parsing and SDK lifecycle |

The SDK itself is framework-independent because it accepts ordinary Python numbers and uses only local standard-library sockets.

## Honest limits

- Process discovery cannot safely infer Python variables that are absent from the command line.
- TensorBoard support focuses on scalar summaries; images, histograms, graphs, and profiler traces are ignored.
- ETA is based on the latest reported speed and does not predict validation, checkpoint, or data-loader stalls.
- Apple changes temperature sensor names between chip generations. TrainBar filters valid chip sensors by family and shows the hottest reading; it does not estimate missing data.
