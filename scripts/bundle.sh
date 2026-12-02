#!/usr/bin/env bash
# Usage: scripts/bundle.sh [--universal] [--version <X.Y.Z|X.Y.Z-rc.N>] [--build <N>]
set -euo pipefail
cd "$(dirname "$0")/.."

UNIVERSAL=0
VERSION=""
BUILD_NUMBER=""
while [ $# -gt 0 ]; do
    case "$1" in
        --universal) UNIVERSAL=1; shift ;;
        --version)
            if [ $# -lt 2 ] || [ -z "$2" ]; then echo "error: --version needs a value" >&2; exit 1; fi
            VERSION="$2"; shift 2 ;;
        --build)
            if [ $# -lt 2 ] || ! [[ "$2" =~ ^[1-9][0-9]{0,8}$ ]]; then
                echo "error: --build needs a positive integer of up to 9 digits" >&2
                exit 1
            fi
            BUILD_NUMBER="$2"; shift 2 ;;
        *) echo "error: unknown argument '$1'" >&2; exit 1 ;;
    esac
done

# Validate before building so a bad call wastes no build time.
if [ -n "$VERSION" ] && ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]; then
    echo "error: version must look like X.Y.Z or X.Y.Z-rc.N, got '$VERSION'" >&2
    exit 1
fi

BUILD_ARGS=(-c release)
if [ "$UNIVERSAL" -eq 1 ]; then
    BUILD_ARGS+=(--arch arm64 --arch x86_64)
fi

swift build "${BUILD_ARGS[@]}"
# Ask SwiftPM for the path: universal builds land outside .build/release.
BIN="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/Revlimiter"

APP=build/Revlimiter.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/Revlimiter"
mkdir -p "$APP/Contents/Resources"
cp Resources/ProviderIcons/*.png "$APP/Contents/Resources/"
cp Resources/Revlimiter.icns "$APP/Contents/Resources/"
cp -R Resources/en.lproj Resources/zh-Hant.lproj "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# The repo plist stays at 0.0.0; only the bundled copy gets the release version.
# macOS wants numeric versions in Info.plist, so an -rc.N suffix is dropped here.
# Must happen before codesign, which seals Info.plist.
if [ -n "$VERSION" ]; then
    BASE_VERSION="${VERSION%%-*}"
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $BASE_VERSION" "$APP/Contents/Info.plist"
    BUILD_NUMBER="${BUILD_NUMBER:-$BASE_VERSION}"
fi
if [ -n "$BUILD_NUMBER" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"
fi

codesign --force --sign - "$APP"
echo "Built $APP"
