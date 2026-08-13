# Dependencies

TrainBar v0.1 is intentionally small and macOS-only.

## Runtime

| Component | Requirement | Notes |
|---|---|---|
| TrainBar app | Apple Silicon Mac, macOS 14+ | No Homebrew or third-party runtime |
| Automatic discovery | `/bin/ps`, optional `/usr/sbin/lsof` | Both ship with macOS; `lsof` is used only to resolve working directories |
| System metrics | Darwin Mach APIs and IOKit | CPU, memory, Apple GPU utilization, and Apple Silicon temperature sensors |
| Python SDK | Python 3.9+ | Standard library only; no required packages |
| TensorBoard reader | Existing `events.out.tfevents.*` files | TensorBoard itself is not a TrainBar dependency |

PyTorch, Transformers, Lightning, Stable-Baselines3, TensorBoard, Accelerate, and DeepSpeed are **compatibility targets**, not TrainBar dependencies. Install only the frameworks used by the training project.

## Build

| Tool | Source | Purpose |
|---|---|---|
| Swift 6 compiler and macOS SDK | Xcode Command Line Tools | Compile the app and core library |
| `codesign`, `plutil` | macOS | Validate and ad-hoc sign local builds |
| `hdiutil`, `ditto`, `shasum` | macOS | Create and verify the DMG |
| `sips`, `iconutil` | macOS | Rebuild app icons when needed |
| Python 3.9+ | macOS or python.org | Run SDK tests and examples |

The Swift package declares no external packages. The Python SDK declares an empty dependency list.

## Optional public-release credentials

A broadly distributable DMG should use an Apple Developer ID Application certificate and Apple notarization credentials. They are not stored in this repository and are not required for source builds.
