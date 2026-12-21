#!/usr/bin/env bash
set -uo pipefail
unset CDPATH
export LC_ALL=C

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
repo_plist="$scripts_dir/../Resources/Info.plist"
plistbuddy=/usr/libexec/PlistBuddy

usage() {
    echo "usage: scripts/verify-release.sh --version <X.Y.Z|X.Y.Z-rc.N> [--source gh|curl|local] [--dir <DIR>] [--repo <owner/name>]" >&2
}

usage_error() {
    echo "error: $1" >&2
    usage
    exit 2
}

version=""
source_mode=gh
dir=""
dir_set=0
repo=stanleyoho/revlimiter

while [ $# -gt 0 ]; do
    case "$1" in
        --version|--source|--dir|--repo)
            [ $# -ge 2 ] || usage_error "missing value for $1"
            case "$1" in
                --version) version="$2" ;;
                --source) source_mode="$2" ;;
                --dir) dir="$2"; dir_set=1 ;;
                --repo) repo="$2" ;;
            esac
            shift 2
            ;;
        *) usage_error "unknown argument '$1'" ;;
    esac
done

version_re='^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$'
repo_re='^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
build_re='^[0-9]+(\.[0-9]+){0,2}$'

[ -n "$version" ] || usage_error "--version is required"
[[ "$version" =~ $version_re ]] || usage_error "version must look like X.Y.Z or X.Y.Z-rc.N, got '$version'"
[[ "$repo" =~ $repo_re ]] || usage_error "repo must look like owner/name, got '$repo'"

case "$source_mode" in
    gh|curl)
        [ "$dir_set" = 0 ] || usage_error "--dir is only valid with --source local"
        ;;
    local)
        [ "$dir_set" = 1 ] || usage_error "--source local requires --dir"
        [ -d "$dir" ] || usage_error "--dir is not an existing directory: $dir"
        ;;
    *) usage_error "source must be gh, curl or local, got '$source_mode'" ;;
esac

dmg_name="Revlimiter-$version.dmg"
sha_name="$dmg_name.sha256"
expected_version="${version%-rc.*}"

work=""
base=""
mnt=""
mounted=0
downloading=0
fail_count=0

detach_mount() {
    for _ in 1 2 3; do
        hdiutil detach "$mnt" >/dev/null 2>&1 && return 0
        sleep 1
    done
    hdiutil detach -force "$mnt" >/dev/null 2>&1
}

cleanup() {
    local rc=$? keep=0
    if [ "$downloading" = 1 ] && [ -n "$base" ]; then
        rm -rf "$base"
    fi
    if [ "$mounted" = 1 ]; then
        if ! detach_mount; then
            keep=1
            echo "error: could not detach $mnt" >&2
            [ "$rc" -ne 0 ] || rc=1
        fi
    fi
    if [ "$keep" = 0 ] && [ -n "$work" ]; then
        rm -rf "$work"
    fi
    exit "$rc"
}

trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

pass() {
    printf 'PASS %s: %s\n' "$1" "$2"
}

fail() {
    printf 'FAIL %s: %s\n' "$1" "$2"
    fail_count=$((fail_count + 1))
}

skip() {
    fail "$1" "skipped, $2"
}

stop() {
    echo "summary: $fail_count check(s) failed"
    exit 1
}

read_key() {
    "$plistbuddy" -c "Print :$2" "$1" 2>/dev/null
}

download_gh() {
    command -v gh >/dev/null 2>&1 || { echo "gh not found" >&2; return 1; }
    gh release download "v$version" -R "$repo" -p "$dmg_name" -p "$sha_name" -D "$base" </dev/null
}

download_curl() {
    local name
    for name in "$dmg_name" "$sha_name"; do
        curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 20 --max-time 600 \
            -o "$base/$name" "https://github.com/$repo/releases/download/v$version/$name" || return 1
    done
}

if [ "$source_mode" = local ]; then
    base="$(cd "$dir" && pwd)"
else
    base="$(mktemp -d "${TMPDIR:-/tmp}/verify-release.XXXXXX")" || exit 1
    downloading=1
    if "download_$source_mode"; then
        downloading=0
        pass download "$base"
    else
        fail download "could not download v$version from $repo with $source_mode"
        stop
    fi
fi

dmg="$base/$dmg_name"
sha_file="$base/$sha_name"

problems=""
for f in "$dmg" "$sha_file"; do
    if [ -L "$f" ]; then
        problems="$problems $f is a symbolic link;"
    elif [ ! -e "$f" ]; then
        problems="$problems $f is missing;"
    elif [ ! -f "$f" ]; then
        problems="$problems $f is not a regular file;"
    fi
done
if [ -n "$problems" ]; then
    fail files "${problems# }"
    stop
fi
pass files "$dmg_name, $sha_name"

sha_size="$(wc -c < "$sha_file" | tr -d ' ')"
sha_line_size=$((64 + 2 + ${#dmg_name}))
raw=""
if [ "$sha_size" = "$sha_line_size" ] || [ "$sha_size" = "$((sha_line_size + 1))" ]; then
    raw="$(cat "$sha_file"; printf x)" 2>/dev/null
    raw="${raw%x}"
    if [ "${#raw}" != "$sha_size" ]; then
        raw=""
    fi
    raw="${raw%$'\n'}"
fi
version_pattern="${version//./\\.}"
sha_re="^[0-9a-f]{64}  Revlimiter-${version_pattern}\\.dmg\$"
if ! [[ "$raw" =~ $sha_re ]]; then
    fail sha256-format "expected exactly one line '<64 lowercase hex>  $dmg_name'"
    stop
fi
pass sha256-format "$sha_name"

work="$(mktemp -d "${TMPDIR:-/tmp}/verify-release.XXXXXX")" || exit 1
mnt="$work/mnt"
mkdir "$mnt"
image="$work/$dmg_name"
if ! cp "$dmg" "$image" 2>"$work/attach.err"; then
    fail sha256 "cannot copy the image: $(tr '\n' ' ' < "$work/attach.err")"
    stop
fi

expected_sha="${raw%% *}"
actual_sha="$(shasum -a 256 "$image" | awk '{print $1}')"
if [ "$actual_sha" != "$expected_sha" ]; then
    fail sha256 "expected $expected_sha, got $actual_sha"
    stop
fi
pass sha256 "$actual_sha"

mounted=1
if hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$mnt" "$image" >/dev/null 2>"$work/attach.err" </dev/null; then
    pass mount "$mnt"
else
    mounted=0
    fail mount "hdiutil attach failed: $(tr '\n' ' ' < "$work/attach.err")"
    stop
fi

app=""
app_ok=0
shopt -s nullglob dotglob
apps=("$mnt"/*.app)
shopt -u nullglob dotglob
if [ "${#apps[@]}" -ne 1 ]; then
    fail app "expected exactly one .app at the image root, found ${#apps[@]}"
elif [ "$(basename "${apps[0]}")" != Revlimiter.app ]; then
    fail app "expected Revlimiter.app, found $(basename "${apps[0]}")"
elif [ -L "${apps[0]}" ]; then
    fail app "Revlimiter.app is a symbolic link"
elif [ ! -d "${apps[0]}" ]; then
    fail app "Revlimiter.app is not a directory"
else
    app="${apps[0]}"
    app_ok=1
    pass app "Revlimiter.app"
fi

expected_id="$(read_key "$repo_plist" CFBundleIdentifier)"
plist="$app/Contents/Info.plist"

if [ "$app_ok" = 0 ]; then
    for label in bundle-id version build archs codesign signature; do
        skip "$label" "app check failed"
    done
    stop
fi

if [ -z "$expected_id" ]; then
    fail bundle-id "cannot read CFBundleIdentifier from $repo_plist"
elif [ ! -f "$plist" ]; then
    fail bundle-id "skipped, Info.plist is missing"
else
    actual_id="$(read_key "$plist" CFBundleIdentifier)"
    if [ "$actual_id" = "$expected_id" ]; then
        pass bundle-id "$actual_id"
    else
        fail bundle-id "expected $expected_id, got '${actual_id:-missing}'"
    fi
fi

if [ ! -f "$plist" ]; then
    skip version "Info.plist is missing"
    skip build "Info.plist is missing"
else
    actual_version="$(read_key "$plist" CFBundleShortVersionString)"
    if [ "$actual_version" = "$expected_version" ]; then
        pass version "$actual_version"
    else
        fail version "expected $expected_version, got '${actual_version:-missing}'"
    fi
    actual_build="$(read_key "$plist" CFBundleVersion)"
    if [[ "$actual_build" =~ $build_re ]]; then
        pass build "$actual_build"
    else
        fail build "CFBundleVersion must match $build_re, got '${actual_build:-missing}'"
    fi
fi

if archs="$(lipo -archs "$app/Contents/MacOS/Revlimiter" 2>&1)"; then
    read -ra arch_list <<<"$archs"
    sorted_archs="$(printf '%s\n' "${arch_list[@]}" | sort | tr '\n' ' ')"
    if [ "$sorted_archs" = "arm64 x86_64 " ]; then
        pass archs "$archs"
    else
        fail archs "expected arm64 and x86_64, got '$archs'"
    fi
else
    fail archs "lipo failed: $archs"
fi

if verify_out="$(codesign --verify --deep --strict "$app" 2>&1)"; then
    pass codesign "valid"
else
    fail codesign "${verify_out//$'\n'/; }"
fi

if sig_out="$(codesign -dv "$app" 2>&1)"; then
    sig_kind="$(printf '%s\n' "$sig_out" | sed -n 's/^Signature=//p')"
    sig_id="$(printf '%s\n' "$sig_out" | sed -n 's/^Identifier=//p')"
    if [ "$sig_kind" = adhoc ] && [ -n "$expected_id" ] && [ "$sig_id" = "$expected_id" ]; then
        pass signature "adhoc, Identifier=$sig_id"
    else
        fail signature "expected Signature=adhoc and Identifier=$expected_id, got Signature=${sig_kind:-none} Identifier=${sig_id:-none}"
    fi
else
    fail signature "${sig_out//$'\n'/; }"
fi

if detach_mount; then
    mounted=0
else
    fail detach "$mnt"
fi

if [ "$fail_count" -ne 0 ]; then
    stop
fi
echo "summary: all checks passed"
