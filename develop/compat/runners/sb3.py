"""Tiny offline Stable-Baselines3 PPO + TensorBoard compatibility case."""

from __future__ import annotations

import argparse
from pathlib import Path

from _common import finite_metric, list_files, monitor_run, run_case


def train(output_dir: Path):
    import numpy as np
    import gymnasium as gym
    from gymnasium import spaces
    from stable_baselines3 import PPO
    from stable_baselines3.common.callbacks import BaseCallback
    from stable_baselines3.common.vec_env import DummyVecEnv

    class TinyEnv(gym.Env):
        metadata = {"render_modes": []}

        def __init__(self):
            super().__init__()
            self.observation_space = spaces.Box(
                low=-1.0, high=1.0, shape=(4,), dtype=np.float32
            )
            self.action_space = spaces.Discrete(2)
            self.step_count = 0

        def reset(self, *, seed=None, options=None):
            super().reset(seed=seed)
            self.step_count = 0
            return np.zeros(4, dtype=np.float32), {}

        def step(self, action):
            target = self.step_count % 2
            reward = 1.0 if int(action) == target else 0.0
            self.step_count += 1
            terminated = self.step_count >= 4
            observation = np.full(4, self.step_count / 4.0, dtype=np.float32)
            return observation, reward, terminated, False, {}

    class TrainBarCallback(BaseCallback):
        def __init__(self, run):
            super().__init__(verbose=0)
            self.run = run

        def _on_step(self):
            values = {}
            rewards = self.locals.get("rewards")
            if rewards is not None:
                try:
                    values["reward"] = float(np.asarray(rewards).mean())
                except (TypeError, ValueError):
                    pass
            clean = {key: finite_metric(value) for key, value in values.items()}
            self.run.update(
                int(self.num_timesteps),
                **{key: value for key, value in clean.items() if value is not None},
            )
            return True

    tensorboard_root = output_dir / "tensorboard"
    env = DummyVecEnv([TinyEnv])
    try:
        with monitor_run(total=8, name="compat-stable-baselines3") as run:
            model = PPO(
                "MlpPolicy",
                env,
                n_steps=4,
                batch_size=4,
                n_epochs=1,
                learning_rate=0.001,
                gamma=0.95,
                seed=0,
                device="cpu",
                verbose=0,
                tensorboard_log=str(tensorboard_root),
            )
            model.learn(
                total_timesteps=8,
                callback=TrainBarCallback(run),
                tb_log_name="compat",
                progress_bar=False,
            )
            steps = int(model.num_timesteps)
    finally:
        env.close()

    event_files = list_files(tensorboard_root, "events.out.tfevents.*")
    if not event_files:
        raise RuntimeError("Stable-Baselines3 produced no TensorBoard event file")
    return {
        "steps": steps,
        "artifacts": {"tensorboard": event_files},
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    return run_case(
        "stable_baselines3",
        args.output_dir,
        train,
        ["torch", "stable_baselines3", "gymnasium", "tensorboard"],
    )


if __name__ == "__main__":
    raise SystemExit(main())
