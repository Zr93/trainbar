#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_PNG="${TRAINBAR_ICON_SOURCE:-$PROJECT_DIR/Resources/AppIcon.png}"
OUTPUT_ICNS="${TRAINBAR_ICON_OUTPUT:-$PROJECT_DIR/Resources/TrainBar.icns}"

for tool in sips iconutil; do
    command -v "$tool" >/dev/null 2>&1 || {
        echo "Missing required macOS tool: $tool" >&2
        exit 1
    }
done

[[ -f "$SOURCE_PNG" ]] || {
    echo "Icon source not found: $SOURCE_PNG" >&2
    exit 1
}

ICON_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/trainbar-icon.XXXXXX")"
ICONSET="$ICON_ROOT/TrainBar.iconset"
mkdir -p "$ICONSET"

cleanup() {
    rm -rf "$ICON_ROOT"
}
trap cleanup EXIT

render() {
    local pixels="$1"
    local filename="$2"
    sips -z "$pixels" "$pixels" "$SOURCE_PNG" --out "$ICONSET/$filename" >/dev/null
}

render 16 icon_16x16.png
render 32 icon_16x16@2x.png
render 32 icon_32x32.png
render 64 icon_32x32@2x.png
render 128 icon_128x128.png
render 256 icon_128x128@2x.png
render 256 icon_256x256.png
render 512 icon_256x256@2x.png
render 512 icon_512x512.png
render 1024 icon_512x512@2x.png

iconutil -c icns "$ICONSET" -o "$OUTPUT_ICNS"
echo "Built $OUTPUT_ICNS from $SOURCE_PNG"
