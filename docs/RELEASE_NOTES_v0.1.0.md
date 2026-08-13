# TrainBar v0.1.0

The first public macOS release of TrainBar turns local Python training jobs into a compact, one-click menu bar dashboard.

## Highlights

- Discover local Python, `torchrun`, Accelerate, and DeepSpeed processes without code changes.
- Add exact progress, ETA, lifecycle, and metrics with a dependency-free Python SDK.
- Read TensorBoard scalar events from PyTorch, Transformers, Lightning, and Stable-Baselines3 workflows.
- Pin, number, reorder, inspect, interrupt, archive, and remove runs from a resizable bilingual panel.
- Track whole-machine CPU, Apple GPU, memory, and supported Apple Silicon chip temperatures.
- Keep all monitoring traffic and history on the local Mac.

## Requirements

- Apple Silicon Mac
- macOS 14 or newer
- Python 3.9+ only when using the optional SDK

## Known limits

- The downloadable build is macOS-only and arm64-only.
- Remote servers, Windows, and a possible mobile companion remain roadmap items.
- The repository packaging script produces an ad-hoc signed build; public binary distribution should add Developer ID signing and Apple notarization.
