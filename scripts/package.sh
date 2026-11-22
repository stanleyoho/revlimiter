#!/usr/bin/env bash
# Usage: scripts/package.sh --version X.Y.Z
# Produces dist/Revlimiter.{dmg,zip}, their .sha256 files and SHA256SUMS.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=""
while [ $# -gt 0 ]; do
    case "$1" in
        --version)
            if [ $# -lt 2 ]; then echo "error: --version needs a value" >&2; exit 1; fi
            VERSION="$2"; shift 2 ;;
        *) echo "error: unknown argument '$1'" >&2; exit 1 ;;
    esac
done

# Validate before touching dist/ so a bad call leaves it as it was.
if [ -z "$VERSION" ]; then
    echo "usage: scripts/package.sh --version X.Y.Z" >&2
    exit 1
fi
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "error: version must look like X.Y.Z, got '$VERSION'" >&2
    exit 1
fi

rm -rf dist
mkdir dist

scripts/bundle.sh --universal --version "$VERSION"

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
# the zip and dmg are made, so both ship the notarized app.

# ditto keeps resource forks and symlinks that plain zip would mangle.
ditto -c -k --sequesterRsrc --keepParent "$APP" dist/Revlimiter.zip

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Revlimiter -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov dist/Revlimiter.dmg

# Run inside dist/ so the checksum files hold bare filenames and verify in place.
(
    cd dist
    shasum -a 256 Revlimiter.dmg > Revlimiter.dmg.sha256
    shasum -a 256 Revlimiter.zip > Revlimiter.zip.sha256
    shasum -a 256 Revlimiter.dmg Revlimiter.zip > SHA256SUMS
)
echo "Packaged dist/ for version $VERSION"
