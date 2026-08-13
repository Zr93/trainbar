# TrainBar Python SDK

`trainbar` is a tiny, dependency-free client for the local TrainBar app. It
uses a Unix datagram and a daemon heartbeat, so a missing or closed app never
blocks or fails the training process.

```python
from trainbar import monitor

with monitor(total=10_000, name="Network Training", unit="step") as run:
    for step in range(10_000):
        loss, reward = train_one_step()
        run.update(step + 1, loss=loss, reward=reward)
```

On macOS the default destination is:

```text
~/Library/Application Support/TrainBar/trainbar.sock
```

Set `TRAINBAR_SOCKET` to force another Unix datagram path. An explicit
`socket_path=` argument takes precedence over the environment variable. The
default heartbeat publishes the latest in-memory snapshot at most once per
second; `heartbeat_interval=` can be lowered for an explicitly more responsive
display or for tests.

Only finite real-valued metric arguments are sent. `bool`, `NaN`, infinities,
and non-numeric values are ignored. Context-manager exit reports `completed`,
or `failed`/`interrupted` when the wrapped training code raises, while the
original training exception is still propagated.

## Local checks

From this directory:

```bash
python -m unittest discover -s tests -v
python benchmarks/benchmark_monitor.py --updates 100000
```
