#!/usr/bin/env bash
# Regenerates Resources/Revlimiter.icns and docs/images/icon.png.
set -euo pipefail
cd "$(dirname "$0")/.."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ICONSET="$TMP/Revlimiter.iconset"

swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns -o Resources/Revlimiter.icns "$ICONSET"
mkdir -p docs/images
cp "$ICONSET/icon_256x256@2x.png" docs/images/icon.png
echo "Wrote Resources/Revlimiter.icns and docs/images/icon.png"
