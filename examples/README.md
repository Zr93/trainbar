# TrainBar examples

These examples use generic local jobs and do not depend on a specific training framework.

## Minimal loop

Install the SDK from the repository root:

```bash
python3 -m pip install ./sdk/python
python3 examples/minimal_training.py
```

The essential integration is:

```python
from trainbar import monitor

with monitor(total=num_steps, name="LLM Training 1") as run:
    for step in range(num_steps):
        loss = train_one_step()
        run.update(step + 1, loss=loss)
```

Use the number of **completed** steps. If a loop resumes at step 400, report 401 after the next completed iteration.

## Existing `try` / `finally` lifecycle

When wrapping the whole loop is inconvenient, keep the monitor beside the existing lifecycle:

```python
from trainbar import monitor

run = monitor(total=max_steps, name="Network Training", unit="step")
try:
    for step in range(start_step, max_steps):
        metrics = train_one_step()
        run.update(step + 1, **metrics)
except KeyboardInterrupt:
    run.finish("interrupted")
    raise
except Exception as error:
    run.finish("failed", str(error))
    raise
else:
    run.finish("completed")
```

`finish()` is idempotent. Monitoring errors are swallowed; training exceptions are not.

## Custom command-line adapter

Process discovery understands common arguments such as `--max-steps`, `--epochs`, `--total-timesteps`, `--logging-dir`, and `--tensorboard-log`. For a different CLI, add an adapter to `customAdapters` in the TrainBar config:

```json
{
  "id": "custom-trainer",
  "displayName": "Custom Trainer",
  "enabled": true,
  "commandPattern": "train_custom\\.py",
  "totalArgument": "--iterations",
  "logDirectoryArgument": "--events-dir",
  "metricAliases": {
    "train/loss": "loss",
    "performance/samples_per_second": "speed"
  }
}
```

The default config lives at:

```text
~/Library/Application Support/TrainBar/config.json
```

## Framework loggers

If a framework already emits TensorBoard scalar events, keep that logger. TrainBar can read the event directory when it appears in the process command through a supported argument. The Python SDK is still the most reliable choice when exact total, lifecycle, and ETA matter.
