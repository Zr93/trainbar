#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build/manual"
SDK_PATH="${TRAINBAR_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk}"
TARGET="$(uname -m)-apple-macosx14.0"
TEMP_DIR="$(mktemp -d /tmp/trainbar-e2e.XXXXXX)"
SOCKET_PATH="$TEMP_DIR/trainbar.sock"

swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -parse-as-library \
    -I "$BUILD_DIR" \
    "$BUILD_DIR/TrainBarCore.o" \
    "$PROJECT_DIR/Sources/TrainBarApp/Services/UnixDatagramServer.swift" \
    "$PROJECT_DIR/Tools/SocketProbe.swift" \
    -o "$BUILD_DIR/socket-probe"

"$BUILD_DIR/socket-probe" "$SOCKET_PATH" &
RECEIVER_PID=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
    [[ -S "$SOCKET_PATH" ]] && break
    sleep 0.05
done

PYTHONPATH="$PROJECT_DIR/sdk/python" TRAINBAR_SOCKET="$SOCKET_PATH" python3 -c \
    'from trainbar import monitor; import time; r=monitor(total=10,name="e2e",heartbeat_interval=.05); r.update(4,loss=.25,reward=3); time.sleep(.08); r.finish()'
wait "$RECEIVER_PID"
