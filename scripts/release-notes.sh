#!/usr/bin/env bash
# Usage: scripts/release-notes.sh <vX.Y.Z|X.Y.Z|vX.Y.Z-rc.N|X.Y.Z-rc.N>
# Prints the CHANGELOG section of the base version plus the unsigned-build notice.
# An -rc.N tag also gets a pre-release notice; an official tag requires a dated heading.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
    echo "usage: scripts/release-notes.sh <vX.Y.Z|X.Y.Z|vX.Y.Z-rc.N|X.Y.Z-rc.N>" >&2
    exit 1
fi
FULL="${1#v}"
if ! [[ "$FULL" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]]; then
    echo "error: version must look like X.Y.Z or X.Y.Z-rc.N, got '$1'" >&2
    exit 1
fi
# The CHANGELOG section belongs to the base version; an rc shares its section.
VERSION="${FULL%%-*}"
IS_RC=0
if [ "$FULL" != "$VERSION" ]; then IS_RC=1; fi

# Body runs until the next "## [" heading or the link-reference block at the file end.
BODY="$(awk -v ver="$VERSION" '
    BEGIN { found = 0 }
    found && (/^## \[/ || /^\[[^]]+\]: http/) { exit }
    found { print }
    index($0, "## [" ver "]") == 1 { found = 1 }
' CHANGELOG.md)"

# Strip leading and trailing blank lines; an empty section counts as missing.
BODY="$(printf '%s\n' "$BODY" | awk '
    NF { started = 1 }
    started { lines[++n] = $0 }
    END {
        while (n > 0 && lines[n] ~ /^[[:space:]]*$/) n--
        for (i = 1; i <= n; i++) print lines[i]
    }')"

if [ -z "$BODY" ]; then
    echo "error: no non-empty CHANGELOG section for version $VERSION" >&2
    exit 1
fi

# An official release must not ship an undated ("Unreleased") changelog.
if [ "$IS_RC" -eq 0 ]; then
    HEADING="$(awk -v ver="$VERSION" 'index($0, "## [" ver "]") == 1 { print; exit }' CHANGELOG.md)"
    DATED='^## \[[^]]+\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$'
    if ! [[ "$HEADING" =~ $DATED ]]; then
        echo "error: CHANGELOG heading for version $VERSION has no YYYY-MM-DD date (found '$HEADING'); set the release date before tagging v$VERSION" >&2
        exit 1
    fi
fi

printf '%s\n' "$BODY"
if [ "$IS_RC" -eq 1 ]; then
    cat <<'RCNOTICE'

---

**This is a pre-release build for testing.** It is not the official release. Normal users should wait for the latest release.
RCNOTICE
fi
cat <<'NOTICE'

---

**This build is not notarized by Apple.** macOS blocks the first launch of apps from unidentified developers. Follow [First launch](https://github.com/stanleyoho/revlimiter#first-launch) in the README to open it. Verify your download with the `.sha256` file.
NOTICE
