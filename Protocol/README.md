# TrainBar monitor protocol v1

TrainBar SDK events are best-effort JSON datagrams. Monitoring is deliberately
one-way: a missing receiver, dropped packet, or restarted UI never blocks the
training process.

## Local transports

- macOS: `AF_UNIX` datagram at
  `~/Library/Application Support/TrainBar/trainbar.sock`.

The socket path is configurable for local testing. A payload should remain
below 64 KiB.

## Lifecycle

Each run uses a stable UUID `run_id` and sends:

1. `start` once when the monitor is created.
2. `update` heartbeat snapshots at a bounded rate, currently 1 Hz by default.
3. `finish` once with `completed`, `failed`, or `interrupted` status.

Events are full snapshots rather than deltas. Receivers can recover after a UI
restart from the next heartbeat without asking the trainer to resend history.

## Compatibility rules

- `version` is currently `1`; additive optional fields remain v1-compatible.
- Unknown fields must be ignored.
- Missing optional values mean unknown and must not be displayed as zero.
- `step`, `total`, speed, and metrics must be finite JSON numbers.
- `timestamp` is Unix epoch seconds in UTC.
- Receivers identify a run by `run_id`, falling back to PID only for malformed
  legacy senders.

The machine-readable contract is in `monitor-event.schema.json`.
