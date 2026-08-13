---
name: connect-trainbar
description: Add minimal TrainBar progress reporting to an existing Python training script. Use when a user asks to monitor a local deep-learning, reinforcement-learning, fine-tuning, simulation, or other iterative Python job with TrainBar while preserving the existing training behavior.
---

# Connect TrainBar

Add the smallest correct integration to the existing training loop.

1. Locate the real outer progress loop and its completed-step counter. Do not instrument data-loader workers or inner minibatch loops unless they are the user's intended progress unit.
2. Add `from trainbar import monitor` near the other imports.
3. Prefer a context manager around the existing loop:

```python
with monitor(total=total_steps, name="Training run", unit="step") as run:
    for step in range(total_steps):
        metrics = train_one_step()
        run.update(step + 1, loss=metrics["loss"])
```

4. Report the number of completed units. Preserve resume offsets: after completing resumed step 400, report 401.
5. Pass only useful finite numeric metrics. Do not serialize tensors, models, batches, text, secrets, or large dictionaries. Convert scalar tensors only when the training code already does so for logging.
6. Preserve existing exception, checkpoint, signal, and cleanup behavior. If wrapping the loop would alter lifecycle code, create `run = monitor(...)` beside it and call `run.finish(...)` from the existing success/failure/interruption branches.
7. Avoid extra per-step work. `run.update(...)` should sit beside an existing logger call and execute once per intended progress unit.
8. Run the script's existing syntax check or smallest safe test. If the `trainbar` package is unavailable, tell the user to run `python3 -m pip install ./sdk/python` from a TrainBar checkout.

The SDK supports Python 3.9+, has no package dependencies, uses a local Unix datagram on macOS, and silently ignores a missing TrainBar app. It is framework-independent and can coexist with PyTorch, Transformers, Lightning, Stable-Baselines3, TensorBoard, Accelerate, and DeepSpeed.
