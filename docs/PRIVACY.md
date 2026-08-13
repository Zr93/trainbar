# Privacy model

TrainBar is local-first software.

## Data it reads

- Local process metadata exposed by macOS: PID, parent PID, command, elapsed time, CPU, memory, and working directory.
- TensorBoard scalar event files only when their directory is discoverable from a monitored command.
- Local SDK events sent by the user's own training process.
- Whole-machine CPU, memory, Apple GPU utilization, and supported chip-temperature sensors.

## Data it stores

Configuration and completed-run summaries are stored under:

```text
~/Library/Application Support/TrainBar/
```

Archived records may contain a script path, working directory, command, and metrics because those fields are useful when revisiting a run. They stay on the local Mac and can be removed individually or cleared in the app.

## Data it does not send

TrainBar contains no HTTP client, cloud backend, account, advertising SDK, analytics SDK, crash uploader, or update tracker. SDK traffic uses a local Unix datagram socket and is not bound to a network interface.

## Process control

Closing TrainBar does not signal training processes. The only process-control action is the explicit red interrupt command, which requires confirmation and sends `SIGINT` to the selected local run.
