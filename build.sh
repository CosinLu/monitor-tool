#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="MonitorTool.app"
INSTALL_PATH="/Applications/$APP_NAME"
STAGING_DIR="$(mktemp -d)"
STAGING_APP="$STAGING_DIR/$APP_NAME"

cleanup() {
  rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

swift build -c release

mkdir -p "$STAGING_APP/Contents/MacOS"
mkdir -p "$STAGING_APP/Contents/Resources"
cp .build/release/MonitorTool "$STAGING_APP/Contents/MacOS/"
cp Info.plist "$STAGING_APP/Contents/Info.plist"
cp AppIcon.icns "$STAGING_APP/Contents/Resources/"
if [ -d .build/release/MonitorTool_MonitorTool.bundle ]; then
  cp -R .build/release/MonitorTool_MonitorTool.bundle "$STAGING_APP/Contents/Resources/"
fi

codesign --force --deep --sign - "$STAGING_APP"

rm -rf "$SCRIPT_DIR/build"
rm -rf "$INSTALL_PATH"
ditto "$STAGING_APP" "$INSTALL_PATH"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$INSTALL_PATH" >/dev/null 2>&1 || true

echo "Installed $INSTALL_PATH"
