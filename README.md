<p align="center">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="Resources/AppIcon.png" width="112" alt="TrainBar app icon">
</p>

<h1 align="center">TrainBar</h1>

<p align="center">
  <strong>Your local training runs, one click away.</strong><br>
  A lightweight, privacy-first macOS menu bar monitor for Python, deep learning, and reinforcement learning jobs.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111827">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-supported-4CC9F0">
  <img alt="Release v0.1.0" src="https://img.shields.io/badge/release-v0.1.0-2DD4BF">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-FBBF24">
</p>

![TrainBar showing anonymous example runs](docs/images/trainbar-overview.png)

TrainBar answers the question that appears five minutes after launching an experiment: **is it still running, and how far has it got?** It discovers local Python training processes automatically and can show exact progress, ETA, metrics, resource usage, and history when the tiny optional SDK is added.

## Why TrainBar?

- **Zero-code discovery.** See Python, `torchrun`, `accelerate`, and `deepspeed` jobs without changing the training script.
- **Two-line precision.** Add the dependency-free Python SDK for exact step, total, speed, ETA, and metrics.
- **Local by design.** No account, cloud service, browser tab, analytics, or network upload.
- **Safe for training.** Monitoring is best-effort and one-way; closing TrainBar does not stop a run.
- **Tiny hot path.** `update()` changes an in-memory snapshot. A daemon sends at most one local datagram per second by default.
- **A useful menu bar.** Pin important runs, reorder cards, archive completed work, inspect CPU/GPU/memory/temperature, and open a script in Finder.

## Three levels of visibility

| Source | Training-code change | What TrainBar can show | Badge |
|---|---:|---|---|
| Process discovery | None | PID, script, elapsed time, per-process CPU/memory, totals exposed in common CLI arguments | `DISCOVERED` |
| TensorBoard | None | Scalar metrics, latest step, speed, history; total when it is also present in the command | `TENSORBOARD` |
| Python SDK | Usually 2 lines | Exact current/total, ETA, metrics, completion, failure, and interruption | `SDK` |

Unknown data stays unknown. TrainBar never turns a missing total or metric into a made-up value.

## Install

### DMG

Download the Apple Silicon DMG from [GitHub Releases](https://github.com/Zr93/trainbar/releases/latest), open it, and drag **TrainBar** to **Applications**.

> The current v0.1.0 DMG is ad-hoc signed and has not yet been Apple-notarized. macOS may block the first launch; follow the steps below.

### If macOS says “TrainBar Not Opened”

The message **Apple could not verify “TrainBar” is free of malware** means the current build has not been notarized with an Apple Developer ID. It does not mean macOS detected malware.

Recommended method:

1. Click **Done** in the warning dialog.
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the message saying TrainBar was blocked.
4. Click **Open Anyway**.
5. Authenticate with your password or Touch ID, then confirm **Open**.

Alternatively, open **Applications** in Finder, Control-click **TrainBar**, choose **Open**, and confirm once more.

If those options do not appear, technical users can remove quarantine from TrainBar only:

```bash
xattr -dr com.apple.quarantine /Applications/TrainBar.app
open /Applications/TrainBar.app
```

Only do this for a copy downloaded from this repository whose source you trust. **Do not disable Gatekeeper globally.** A future release is planned to use Developer ID signing and Apple notarization.

### Build from source

Requirements:

- Apple Silicon Mac
- macOS 14 or newer
- Xcode Command Line Tools with Swift 6 and a macOS SDK

Clone this repository, then:

```bash
cd TrainBar
./scripts/build_app.sh
open dist/TrainBar.app
```

There are no third-party Swift packages and no Homebrew dependency. See [all runtime and build dependencies](docs/DEPENDENCIES.md).

## Quick start

### 1. No code changes

Open TrainBar, then launch a normal training command:

```bash
python train_network.py --epochs 40 --log-dir runs/network
```

TrainBar will place a process-only match under **Observed runs**. Pin it to the primary list if it is a real training job.

### 2. Exact progress with the Python SDK

Install the local SDK from the repository:

```bash
python3 -m pip install ./sdk/python
```

Add one monitor and one update call:

```python
from trainbar import monitor

with monitor(total=10_000, name="LLM Training 1", unit="step") as run:
    for step in range(10_000):
        loss = train_one_step()
        run.update(step + 1, loss=loss)
```

If TrainBar is closed or absent, the monitor silently drops local events and the training loop continues normally. More patterns are in [examples/README.md](examples/README.md).

## Menu bar modes

Choose a compact label in **Settings → Appearance → Menu bar**:

![TrainBar menu bar label examples](docs/images/menu-bar-modes.svg)

- **Icon only** — the smallest footprint.
- **Active count** — for example, `Train 3`.
- **Count + progress** — for example, `Train 3 · 68%`; progress is the average of runs with a known total.

Settings use a draft preview. Nothing changes until **Apply** is clicked.

## What the app shows

- A resizable glass panel with a maximum height and normal scrolling.
- Numbered, draggable primary run cards.
- Configurable card modules: progress/ETA, timeline, source badge, CPU, GPU, memory, speed, and preferred metrics.
- A fixed system strip for whole-machine CPU, GPU, memory, and the hottest available chip sensor in °C.
- Per-run CPU as logical cores, so `2.9 cores` is clear and macOS multi-core percentages are not mistaken for a 0–100 gauge.
- Details with the full command, metric charts, start time, duration, and script location.
- Completed-run archive with individual removal or clear-all confirmation.
- English and Simplified Chinese UI.

On unsupported hardware or macOS versions, GPU or temperature remains `—`. Temperature uses the hottest valid Apple Silicon CPU/GPU/SoC sensor and does not estimate a value.

## Compatibility

The SDK is framework-independent and works with any Python loop. TrainBar has explicit compatibility coverage for:

- PyTorch and `torch.utils.tensorboard.SummaryWriter`
- Hugging Face `transformers.Trainer`
- PyTorch Lightning `Trainer` + `TensorBoardLogger`
- Stable-Baselines3 PPO
- Python processes launched through `torchrun`, `accelerate launch`, and `deepspeed`

Python SDK requirements: Python 3.9+ and the standard library only. Framework versions are not runtime dependencies of TrainBar. See [COMPATIBILITY.md](docs/COMPATIBILITY.md) for the tested matrix and honest limitations.

## Privacy and safety

- Metrics travel only through a Unix datagram at `~/Library/Application Support/TrainBar/trainbar.sock`.
- TrainBar has no telemetry, analytics, account system, updater, or outbound network client.
- Process discovery reads the local process list and working directories solely for local display.
- The app never injects into Python and never reads model weights or datasets.
- Interrupt is explicit, red, and confirmed twice; quitting TrainBar itself sends no signal to training processes.

Read the full [privacy model](docs/PRIVACY.md) and report security issues using [SECURITY.md](SECURITY.md).

## Build and verify

```bash
./scripts/check.sh
./scripts/package_dmg.sh
```

`check.sh` builds and signs the app, runs the Swift probes, tests the zero-dependency Python SDK, validates local event transport, exercises process grouping, samples system resources, and checks archive behavior.

The DMG script uses only macOS tools, verifies its mounted contents and code signature, and prints a SHA-256 checksum.

## Roadmap

- [ ] Monitor training on remote servers.
- [ ] Add a fully tested Windows version.
- [ ] Explore a mobile companion if enough users want it.

Requests and ideas are very welcome. If people find TrainBar useful, the project will iterate quickly.

## Contributing

Issues and focused pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). The repository includes a tiny [`connect-trainbar` skill](skills/connect-trainbar/SKILL.md) that an AI coding agent can use to add the SDK to an existing training loop with minimal changes.

## License

MIT. See [LICENSE](LICENSE).
