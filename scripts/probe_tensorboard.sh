#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: $0 LOG_DIRECTORY" >&2
    exit 2
fi

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build/manual"
SDK_PATH="${TRAINBAR_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk}"
TARGET="$(uname -m)-apple-macosx14.0"

if [[ ! -f "$BUILD_DIR/TrainBarCore.o" ]]; then
    "$PROJECT_DIR/scripts/build_app.sh" >/dev/null
fi

swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -parse-as-library \
    -I "$BUILD_DIR" \
    "$BUILD_DIR/TrainBarCore.o" \
    "$PROJECT_DIR/Tools/TensorBoardProbe.swift" \
    -o "$BUILD_DIR/tensorboard-probe"

"$BUILD_DIR/tensorboard-probe" "$1"
