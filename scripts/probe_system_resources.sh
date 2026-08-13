#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SDK_PATH="${TRAINBAR_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk}"
TARGET="$(uname -m)-apple-macosx14.0"
BUILD_DIR="$PROJECT_DIR/.build/manual"

swiftc \
    -parse-as-library \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -I "$BUILD_DIR" \
    "$BUILD_DIR/TrainBarCore.o" \
    "$PROJECT_DIR/Tools/SystemResourceProbe.swift" \
    -o "$BUILD_DIR/SystemResourceProbe"

"$BUILD_DIR/SystemResourceProbe"
