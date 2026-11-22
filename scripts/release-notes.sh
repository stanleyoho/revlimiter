#!/usr/bin/env bash
# Usage: scripts/release-notes.sh <vX.Y.Z|X.Y.Z>
# Prints the CHANGELOG section for that version plus the unsigned-build notice.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 1 ]; then
    echo "usage: scripts/release-notes.sh <vX.Y.Z|X.Y.Z>" >&2
    exit 1
fi
VERSION="${1#v}"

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

printf '%s\n' "$BODY"
cat <<'NOTICE'

---

**This build is not notarized by Apple.** macOS blocks the first launch of apps from unidentified developers. Follow [First launch](https://github.com/stanleyoho/revlimiter#first-launch) in the README to open it. Verify your download with the `.sha256` files or `SHA256SUMS`.
NOTICE
