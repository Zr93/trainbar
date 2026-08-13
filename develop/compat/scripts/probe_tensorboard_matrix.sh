#!/bin/sh
# Feed every generated TensorBoard directory through TrainBar's Swift probe.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd)
RESULT_ROOT=${1:?usage: probe_tensorboard_matrix.sh RESULTS_ROOT}
PROBE=${TRAINBAR_TENSORBOARD_PROBE:-"$ROOT/.build/manual/tensorboard-probe"}
REPORT="$RESULT_ROOT/swift-tensorboard-probe.txt"

if [ ! -x "$PROBE" ]; then
    PROBE_SCRIPT="$ROOT/scripts/probe_tensorboard.sh"
    if [ ! -x "$PROBE_SCRIPT" ]; then
        echo "Swift TensorBoard probe is unavailable: $PROBE" >&2
        exit 2
    fi
fi

status=0
: > "$REPORT"
for case_dir in "$RESULT_ROOT"/*; do
    [ -d "$case_dir" ] || continue
    event_file=$(find "$case_dir" -type f -name 'events.out.tfevents.*' -print -quit)
    [ -n "$event_file" ] || continue
    log_dir=$(dirname "$event_file")
    {
        echo "--- $(basename "$case_dir")"
        echo "log_dir=$log_dir"
    } >> "$REPORT"
    if [ -x "$PROBE" ]; then
        if ! "$PROBE" "$log_dir" >> "$REPORT" 2>&1; then
            status=1
        fi
    else
        if ! "$PROBE_SCRIPT" "$log_dir" >> "$REPORT" 2>&1; then
            status=1
        fi
    fi
done

cat "$REPORT"
exit "$status"
