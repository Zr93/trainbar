#!/bin/bash
set -euo pipefail

# Build a small, self-contained installer image using only macOS tools.
# The app is copied into a temporary staging directory, so hdiutil never
# mutates the source bundle or its embedded code signature.

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="${TRAINBAR_APP:-$PROJECT_DIR/dist/TrainBar.app}"
DIST_DIR="$PROJECT_DIR/dist"
ARCH="${TRAINBAR_ARCH:-$(uname -m)}"

require_tool() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "Missing required macOS tool: $1" >&2
        exit 1
    }
}

for tool in codesign ditto hdiutil plutil shasum; do
    require_tool "$tool"
done

if [[ ! -d "$APP_PATH" ]]; then
    echo "No app found at $APP_PATH; building it first."
    "$PROJECT_DIR/scripts/build_app.sh"
fi

if [[ ! -d "$APP_PATH/Contents" || ! -f "$APP_PATH/Contents/Info.plist" ]]; then
    echo "Invalid app bundle: $APP_PATH" >&2
    exit 1
fi

VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$APP_PATH/Contents/Info.plist")"
if [[ -z "$VERSION" ]]; then
    echo "CFBundleShortVersionString is missing from $APP_PATH" >&2
    exit 1
fi

OUTPUT_PATH="${TRAINBAR_DMG_OUTPUT:-$DIST_DIR/TrainBar-$VERSION-macos-$ARCH.dmg}"
mkdir -p "$(dirname "$OUTPUT_PATH")"

# Verify the input before copying it. In the current build this is an
# ad-hoc signature; the check is intentionally agnostic to the identity.
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
ORIGINAL_CDHASH="$(codesign --display --verbose=4 "$APP_PATH" 2>&1 \
    | awk -F= '/^CDHash=/{print $2; exit}' || true)"
if [[ -z "$ORIGINAL_CDHASH" ]]; then
    echo "Could not read the app code-directory hash from $APP_PATH" >&2
    exit 1
fi

STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/trainbar-dmg-staging.XXXXXX")"
MOUNT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/trainbar-dmg-mount.XXXXXX")"
MOUNTED_DEVICE=""

cleanup() {
    local status=$?
    if [[ -n "$MOUNTED_DEVICE" ]]; then
        hdiutil detach "$MOUNTED_DEVICE" >/dev/null 2>&1 || \
            hdiutil detach "$MOUNT_DIR" >/dev/null 2>&1 || true
    else
        # This is harmless when attach never happened or was already detached,
        # and covers the case where parsing hdiutil output failed.
        hdiutil detach "$MOUNT_DIR" >/dev/null 2>&1 || true
    fi
    rm -rf "$STAGING_DIR" "$MOUNT_DIR"
    exit "$status"
}
trap cleanup EXIT

ditto "$APP_PATH" "$STAGING_DIR/TrainBar.app"
ln -s /Applications "$STAGING_DIR/Applications"

# UDZO is broadly supported by Finder and keeps the output compact. -ov makes
# repeated invocations safe when the same version already exists in dist/.
hdiutil create \
    -srcfolder "$STAGING_DIR" \
    -volname "TrainBar" \
    -fs HFS+ \
    -format UDZO \
    -imagekey zlib-level=9 \
    -ov \
    "$OUTPUT_PATH" >/dev/null

hdiutil verify "$OUTPUT_PATH" >/dev/null

# Attach at a caller-owned temporary mountpoint so the verification does not
# depend on a localized /Volumes name. The device is captured for cleanup.
ATTACH_OUTPUT="$(hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT_DIR" "$OUTPUT_PATH")"
MOUNTED_DEVICE="$(printf '%s\n' "$ATTACH_OUTPUT" \
    | awk '$1 ~ /^\/dev\/disk/ {print $1; exit}')"
if [[ -z "$MOUNTED_DEVICE" ]]; then
    echo "Could not determine the mounted DMG device" >&2
    exit 1
fi

MOUNTED_APP="$MOUNT_DIR/TrainBar.app"
[[ -d "$MOUNTED_APP" ]] || {
    echo "Mounted DMG does not contain TrainBar.app" >&2
    exit 1
}
[[ -L "$MOUNT_DIR/Applications" ]] || {
    echo "Mounted DMG does not contain an Applications symlink" >&2
    exit 1
}
[[ "$(readlink "$MOUNT_DIR/Applications")" == "/Applications" ]] || {
    echo "Applications symlink points to an unexpected location" >&2
    exit 1
}
plutil -lint "$MOUNTED_APP/Contents/Info.plist" >/dev/null
codesign --verify --deep --strict --verbose=2 "$MOUNTED_APP"
MOUNTED_CDHASH="$(codesign --display --verbose=4 "$MOUNTED_APP" 2>&1 \
    | awk -F= '/^CDHash=/{print $2; exit}' || true)"
if [[ "$MOUNTED_CDHASH" != "$ORIGINAL_CDHASH" ]]; then
    echo "Mounted app code signature changed during packaging" >&2
    echo "  source:  $ORIGINAL_CDHASH" >&2
    echo "  mounted: $MOUNTED_CDHASH" >&2
    exit 1
fi

# Detach before hashing so the final artifact is no longer in use.
hdiutil detach "$MOUNTED_DEVICE" >/dev/null
MOUNTED_DEVICE=""

SHA256="$(shasum -a 256 "$OUTPUT_PATH" | awk '{print $1}')"
echo "Packaged: $OUTPUT_PATH"
echo "SHA-256: $SHA256"
