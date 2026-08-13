# Compatibility result schema

`run_compat.py` writes one `result.json` per case and an aggregate
`summary.json`/`summary.md`. The files are deliberately plain JSON so a CI job
or a later TrainBar probe can consume them without extra dependencies.

## Case result

Required top-level fields:

| Field | Meaning |
| --- | --- |
| `schema_version` | Result format version, currently `1`. |
| `framework` / `case` | Stable case identifier. |
| `status` | `passed`, `blocked`, or `failed`. A missing dependency is `blocked`, never a pass. |
| `python`, `platform`, `packages` | Reproduction identity and imported package versions. |
| `offline` | Must be `true`; runners set the Hugging Face offline flags and use no hub/model calls. |
| `duration_seconds` | Wall-clock duration for the case. |
| `output_dir` | Directory containing logs and `result.json`. |
| `transport` | `unix` for the captured macOS SDK datagrams. |
| `artifacts.tensorboard` | Event-file paths relative to the case's TensorBoard root. |
| `monitor_events` | Parent-captured SDK event counts and MonitorEvent schema validation. |

`monitor_events.schema_valid` requires every captured datagram to contain the
Swift `MonitorEvent` keys (`version`, `type`, `run_id`, `pid`, `parent_pid`,
`name`, `step`, `total`, `unit`, `speed_per_second`, `metrics`, `status`,
`message`, `timestamp`), finite metric values, and both `start` and `finish`
events. A coalescing heartbeat is allowed to produce zero `update` events in a
very short run; `has_update` remains visible instead of being a hidden gate.

## Aggregate summary

`summary.json` adds `started_at`, `finished_at`, `python_version`,
`output_root`, `counts`, and a `cases` array containing the case results. The
Markdown file is a compact human-readable projection of the same data; it is
not the source of truth.
