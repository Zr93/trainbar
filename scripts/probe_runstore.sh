#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build/manual"
SDK_PATH="${TRAINBAR_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk}"
TARGET="$(uname -m)-apple-macosx14.0"
TEMP_DIR="$(mktemp -d /tmp/trainbar-runstore.XXXXXX)"

cleanup() {
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -parse-as-library \
    -I "$BUILD_DIR" \
    "$BUILD_DIR/TrainBarCore.o" \
    "$PROJECT_DIR/Sources/TrainBarApp/Services/UnixDatagramServer.swift" \
    "$PROJECT_DIR/Sources/TrainBarApp/Store/ArchiveStore.swift" \
    "$PROJECT_DIR/Sources/TrainBarApp/Store/RunStore.swift" \
    "$PROJECT_DIR/Tools/RunStoreProbe.swift" \
    -o "$BUILD_DIR/runstore-probe"

"$BUILD_DIR/runstore-probe" "$TEMP_DIR/data" "$PROJECT_DIR/sdk/python"
