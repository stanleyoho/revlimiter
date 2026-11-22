#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Revlimiter"

APP=build/Revlimiter.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Revlimiter"
mkdir -p "$APP/Contents/Resources"
cp Resources/ProviderIcons/*.png "$APP/Contents/Resources/"
cp Resources/Revlimiter.icns "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"
