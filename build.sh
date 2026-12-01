#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="ChristmasDecoration"
BUILD_DIR="$SCRIPT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building $APP_NAME.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

swiftc \
    -O \
    -whole-module-optimization \
    -framework AppKit \
    -framework CoreGraphics \
    -framework QuartzCore \
    -framework ServiceManagement \
    -framework Foundation \
    "$SCRIPT_DIR"/Sources/*.swift \
    -o "$MACOS_DIR/$APP_NAME"

cp "$SCRIPT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"

# Ad-hoc code signature for clean local launch
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "Done: $APP_BUNDLE"
