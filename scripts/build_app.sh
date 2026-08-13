#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build/manual"
APP_DIR="$PROJECT_DIR/dist/TrainBar.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"

SDK_PATH="${TRAINBAR_SDK:-}"
if [[ -z "$SDK_PATH" ]]; then
    COMPATIBLE_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk"
    if [[ -d "$COMPATIBLE_SDK" ]]; then
        SDK_PATH="$COMPATIBLE_SDK"
    else
        SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
    fi
fi

ARCH="$(uname -m)"
TARGET="$ARCH-apple-macosx14.0"

CORE_SOURCES=()
while IFS= read -r -d '' file; do CORE_SOURCES+=("$file"); done < <(find "$PROJECT_DIR/Sources/TrainBarCore" -name '*.swift' -print0 | sort -z)
APP_SOURCES=()
while IFS= read -r -d '' file; do APP_SOURCES+=("$file"); done < <(find "$PROJECT_DIR/Sources/TrainBarApp" -name '*.swift' -print0 | sort -z)

mkdir -p "$BUILD_DIR" "$MACOS_DIR" "$RESOURCES_DIR"

swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -parse-as-library \
    -whole-module-optimization \
    -emit-module \
    -emit-module-path "$BUILD_DIR/TrainBarCore.swiftmodule" \
    -emit-object \
    -module-name TrainBarCore \
    "${CORE_SOURCES[@]}" \
    -o "$BUILD_DIR/TrainBarCore.o"

swiftc \
    -sdk "$SDK_PATH" \
    -target "$TARGET" \
    -swift-version 6 \
    -O \
    -I "$BUILD_DIR" \
    "$BUILD_DIR/TrainBarCore.o" \
    "${APP_SOURCES[@]}" \
    -o "$MACOS_DIR/TrainBar"

cp "$PROJECT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$PROJECT_DIR/Resources/TrainBar.icns" "$RESOURCES_DIR/TrainBar.icns"
plutil -lint "$APP_DIR/Contents/Info.plist" >/dev/null
codesign --force --sign - "$APP_DIR" >/dev/null

echo "Built $APP_DIR"
