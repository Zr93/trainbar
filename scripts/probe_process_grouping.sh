#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build/manual"
SDK_PATH="${TRAINBAR_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk}"
TARGET="$(uname -m)-apple-macosx14.0"

CORE_SOURCES=()
while IFS= read -r -d '' file; do CORE_SOURCES+=("$file"); done \
    < <(find "$PROJECT_DIR/Sources/TrainBarCore" -name '*.swift' -print0 | sort -z)

swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -parse-as-library \
    "${CORE_SOURCES[@]}" \
    "$PROJECT_DIR/Tools/ProcessGroupingProbe.swift" \
    -o "$BUILD_DIR/process-grouping-probe"

"$BUILD_DIR/process-grouping-probe"
