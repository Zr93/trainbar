#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

"$PROJECT_DIR/scripts/build_app.sh"

SDK_PATH="${TRAINBAR_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk}"
TARGET="$(uname -m)-apple-macosx14.0"
swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -parse-as-library \
    -I "$PROJECT_DIR/.build/manual" \
    "$PROJECT_DIR/.build/manual/TrainBarCore.o" \
    "$PROJECT_DIR/Tools/CoreModelProbe.swift" \
    -o "$PROJECT_DIR/.build/manual/core-model-probe"
"$PROJECT_DIR/.build/manual/core-model-probe"

(
    cd "$PROJECT_DIR/sdk/python"
    python3 -m unittest discover -s tests -v
    python3 -m compileall -q trainbar tests examples benchmarks
)

"$PROJECT_DIR/scripts/probe_socket.sh"
"$PROJECT_DIR/scripts/probe_process_grouping.sh"
"$PROJECT_DIR/scripts/probe_system_resources.sh"
"$PROJECT_DIR/scripts/probe_runstore.sh"

echo "TrainBar checks passed"
