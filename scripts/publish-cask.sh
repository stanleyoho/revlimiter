#!/usr/bin/env bash
# Usage: scripts/publish-cask.sh --version <v> --sha256-file <path> --tap-remote <git url>
set -euo pipefail
export LC_ALL=C

fail() {
    echo "error: $*" >&2
    exit 1
}

version=
sha256_file=
remote=
while [[ $# -gt 0 ]]; do
    case "$1" in
        --version) version="${2:-}" ;;
        --sha256-file) sha256_file="${2:-}" ;;
        --tap-remote) remote="${2:-}" ;;
        *) fail "unknown argument '$1'" ;;
    esac
    [[ $# -ge 2 ]] || fail "$1 needs a value"
    shift 2
done

if [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+-rc\.[0-9]+$ ]]; then
    echo "skipped: pre-release"
    exit 0
fi
version_pattern='^[0-9]+\.[0-9]+\.[0-9]+$'
[[ "$version" =~ $version_pattern ]] || fail "version must look like X.Y.Z"
[[ -n "$remote" ]] || fail "--tap-remote needs a value"
[[ -f "$sha256_file" ]] || fail "checksum must be a regular file"

# Read through EOF, preserving all newlines. A successful read found a NUL.
checksum=
if IFS= read -r -d '' checksum < "$sha256_file"; then
    fail "checksum file contains a NUL byte"
fi
checksum="${checksum%$'\n'}"
checksum_pattern='^([0-9a-f]{64})  Revlimiter-([0-9]+\.[0-9]+\.[0-9]+)\.dmg$'
if ! [[ "$checksum" =~ $checksum_pattern && "${BASH_REMATCH[2]}" == "$version" ]]; then
    fail "expected one checksum for Revlimiter-$version.dmg"
fi
sha256="${BASH_REMATCH[1]}"

if [[ "$remote" == git@* && -z "${HOMEBREW_TAP_DEPLOY_KEY:-}" ]]; then
    echo "::warning::Homebrew cask was not updated because the deploy key is missing"
    exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
work="$(cd "$work" && pwd)"
if [[ "$remote" == git@* ]]; then
    (
        umask 077
        printenv HOMEBREW_TAP_DEPLOY_KEY > "$work/deploy-key"
    )
    printf '%s\n' 'github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl' > "$work/known_hosts"
    export TAP_SSH_KEY="$work/deploy-key" TAP_KNOWN_HOSTS="$work/known_hosts"
    # Git runs this command in a shell, which expands the quoted path variables.
    # shellcheck disable=SC2016
    export GIT_SSH_COMMAND='ssh -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=yes -o IdentitiesOnly=yes -o GlobalKnownHostsFile=/dev/null -o "UserKnownHostsFile=\"$TAP_KNOWN_HOSTS\"" -i "$TAP_SSH_KEY"'
fi
unset HOMEBREW_TAP_DEPLOY_KEY

# Compare decimal components by length and then lexically, avoiding octal and
# integer overflow for versions with leading zeros or very large components.
version_is_newer() {
    local -a left right
    local index a b
    IFS=. read -r -a left <<< "$1"
    IFS=. read -r -a right <<< "$2"
    for index in 0 1 2; do
        a="${left[index]}"
        b="${right[index]}"
        a="${a#"${a%%[!0]*}"}"
        b="${b#"${b%%[!0]*}"}"
        if [[ "$a" == "$b" ]]; then
            continue
        fi
        (( ${#a} > ${#b} )) || { (( ${#a} == ${#b} )) && [[ "$a" > "$b" ]]; }
        return
    done
    return 1
}

git clone --quiet -- "$remote" "$work/tap"
tap="$work/tap"
cask="$tap/Casks/revlimiter.rb"
# Do not follow a Casks symlink from the checkout.
[[ ! -L "$tap/Casks" ]] || fail "tap Casks must be a directory"
if [[ -e "$cask" || -L "$cask" ]]; then
    [[ -f "$cask" && ! -L "$cask" ]] || fail "tap cask must be a regular file"
    tap_version="$(sed -nE 's/^[[:blank:]]*version[[:blank:]]+"([^"]+)"[[:blank:]]*$/\1/p' "$cask")"
    [[ "$tap_version" =~ $version_pattern ]] || fail "could not parse tap cask version"
    if version_is_newer "$tap_version" "$version"; then
        echo "skipped: tap has $tap_version"
        exit 0
    fi
fi

"$(dirname "$0")/make-cask.sh" --version "$version" --sha256 "$sha256" > "$work/revlimiter.rb"
if cmp -s "$work/revlimiter.rb" "$cask"; then
    echo "unchanged"
    exit 0
fi

mkdir -p "$tap/Casks"
mv "$work/revlimiter.rb" "$cask"
git -C "$tap" add -- Casks/revlimiter.rb
git -C "$tap" -c user.name='github-actions[bot]' \
    -c user.email='41898283+github-actions[bot]@users.noreply.github.com' \
    -c commit.gpgSign=false commit --quiet -m "revlimiter $version"
branch="$(git -C "$tap" symbolic-ref HEAD)"
git -C "$tap" push --quiet origin "HEAD:$branch"
echo "published $version"
