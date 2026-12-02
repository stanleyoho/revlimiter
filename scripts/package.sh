#!/usr/bin/env bash
# Usage: scripts/package.sh --version <X.Y.Z|X.Y.Z-rc.N> [--build <N>]
# Produces dist/Revlimiter-<version>.dmg and dist/Revlimiter-<version>.dmg.sha256 only.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=""
BUILD_NUMBER=""
while [ $# -gt 0 ]; do
    case "$1" in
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

# Validate before touching dist/ so a bad call leaves it as it was.
if [ -z "$VERSION" ]; then
    echo "usage: scripts/package.sh --version <X.Y.Z|X.Y.Z-rc.N> [--build <N>]" >&2
    exit 1
fi
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]; then
    echo "error: version must look like X.Y.Z or X.Y.Z-rc.N, got '$VERSION'" >&2
    exit 1
fi

DMG="Revlimiter-$VERSION.dmg"
BUNDLE_ARGS=(--universal --version "$VERSION")
if [ -n "$BUILD_NUMBER" ]; then
    BUNDLE_ARGS+=(--build "$BUILD_NUMBER")
fi

rm -rf dist
mkdir dist

scripts/bundle.sh "${BUNDLE_ARGS[@]}"

APP=build/Revlimiter.app
ARCHS="$(lipo -archs "$APP/Contents/MacOS/Revlimiter")"
for arch in arm64 x86_64; do
    case " $ARCHS " in
        *" $arch "*) ;;
        *) echo "error: binary lacks $arch (has: $ARCHS)" >&2; exit 1 ;;
    esac
done
codesign --verify --deep --strict "$APP"

# TODO(route A): Developer ID signing + notarization + stapling go here, before
# the dmg is made, so it ships the notarized app.

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Revlimiter -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "dist/$DMG"

# Run inside dist/ so the checksum files hold bare filenames and verify in place.
(
    cd dist
    shasum -a 256 "$DMG" > "$DMG.sha256"
)
echo "Packaged dist/ for version $VERSION"
