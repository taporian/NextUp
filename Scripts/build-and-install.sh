#!/bin/bash
# Builds NextUp in Release and installs it into /Applications.
# Usage: ./Scripts/build-and-install.sh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
APP_NAME="NextUp.app"

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

echo "==> Building NextUp (Release)..."
xcodebuild \
  -project "$PROJECT_DIR/NextUp.xcodeproj" \
  -scheme NextUp \
  -configuration Release \
  -derivedDataPath "$BUILD_DIR" \
  -allowProvisioningUpdates \
  build

BUILT_APP="$BUILD_DIR/Build/Products/Release/$APP_NAME"
[ -d "$BUILT_APP" ] || { echo "Build product not found at $BUILT_APP"; exit 1; }

echo "==> Installing to /Applications..."
# The running app holds an open bundle; quit it so the copy can't half-replace it.
osascript -e 'tell application "NextUp" to quit' 2>/dev/null || true
sleep 1
pkill -9 -f "NextUpWidget.appex" 2>/dev/null || true

rm -rf "/Applications/$APP_NAME"
cp -R "$BUILT_APP" "/Applications/$APP_NAME"

LSREG=/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister

# Drop the intermediate build product's registration, otherwise Launchpad lists
# NextUp twice — once from /Applications and once from ./build.
"$LSREG" -u "$BUILT_APP" 2>/dev/null || true

# Re-register so Launchpad/Spotlight point at the installed copy.
"$LSREG" -f "/Applications/$APP_NAME"

echo "==> Installed: /Applications/$APP_NAME"
