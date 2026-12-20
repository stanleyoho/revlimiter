#!/usr/bin/env bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$scripts_dir/.." && pwd)"
verify="$scripts_dir/verify-release.sh"
plistbuddy=/usr/libexec/PlistBuddy
work="$(mktemp -d)"
mount_marker="$(basename "$work")/verify-release."
export TMPDIR="$work"
bg_pid=""

cleanup() {
    if [ -n "$bg_pid" ]; then
        kill "$bg_pid" 2>/dev/null || true
    fi
    rm -rf "$work"
}

trap cleanup EXIT
trap 'exit 1' HUP INT TERM

case_name=setup
count=0
rc=0
out=""
trap 'echo "FAIL $case_name" >&2' ERR

repo_id="$("$plistbuddy" -c 'Print :CFBundleIdentifier' "$repo_root/Resources/Info.plist")"
mkdir "$work/fx" "$work/fakebin"

printf 'int main(void) { return 0; }\n' > "$work/m.c"
clang -arch arm64 -arch x86_64 -o "$work/uni" "$work/m.c"
clang -arch arm64 -o "$work/thin" "$work/m.c"

plist_add() {
    "$plistbuddy" -c "Add :$2 $3" "$1" > /dev/null
}

make_app() {
    local dest="$1" shortver="$2" build="$3" id="$4" bin="$5" plist
    mkdir -p "$dest/Contents/MacOS" "$dest/Contents/Resources"
    cp "$work/$bin" "$dest/Contents/MacOS/Revlimiter"
    echo data > "$dest/Contents/Resources/data.txt"
    plist="$dest/Contents/Info.plist"
    plist_add "$plist" CFBundleIdentifier "string $id"
    plist_add "$plist" CFBundleName "string Revlimiter"
    plist_add "$plist" CFBundleExecutable "string Revlimiter"
    plist_add "$plist" CFBundlePackageType "string APPL"
    plist_add "$plist" LSUIElement "bool true"
    if [ "$shortver" != "-" ]; then
        plist_add "$plist" CFBundleShortVersionString "string $shortver"
    fi
    if [ "$build" != "-" ]; then
        plist_add "$plist" CFBundleVersion "string $build"
    fi
}

write_sha() {
    (cd "$1" && shasum -a 256 "Revlimiter-$2.dmg" > "Revlimiter-$2.dmg.sha256")
}

fx() {
    local name="$1" kv
    shift
    local version=1.0.0 shortver=1.0.0 build=7 id="$repo_id" bin=uni sign=1 tamper=0 apps=one
    for kv in "$@"; do
        case "$kv" in
            version=*) version="${kv#*=}" ;;
            shortver=*) shortver="${kv#*=}" ;;
            build=*) build="${kv#*=}" ;;
            id=*) id="${kv#*=}" ;;
            bin=*) bin="${kv#*=}" ;;
            sign=*) sign="${kv#*=}" ;;
            tamper=*) tamper="${kv#*=}" ;;
            apps=*) apps="${kv#*=}" ;;
        esac
    done
    local stage="$work/stage-$name" dir="$work/fx/$name" app
    rm -rf "$stage"
    mkdir -p "$stage" "$dir"
    case "$apps" in
        none)
            echo hello > "$stage/readme.txt"
            ;;
        link)
            mkdir "$stage/real"
            app="$stage/real/Revlimiter.app"
            make_app "$app" "$shortver" "$build" "$id" "$bin"
            codesign --force -s - "$app" > /dev/null 2>&1
            ln -s real/Revlimiter.app "$stage/Revlimiter.app"
            ;;
        one|two)
            app="$stage/Revlimiter.app"
            make_app "$app" "$shortver" "$build" "$id" "$bin"
            codesign --force -s - "$app" > /dev/null 2>&1
            if [ "$sign" = 0 ]; then
                codesign --remove-signature "$app" > /dev/null 2>&1
            fi
            if [ "$tamper" = 1 ]; then
                echo tamper >> "$app/Contents/Resources/data.txt"
            fi
            if [ "$apps" = two ]; then
                cp -R "$app" "$stage/Other.app"
            fi
            ;;
    esac
    hdiutil create -quiet -srcfolder "$stage" -volname Revlimiter -format UDZO -ov "$dir/Revlimiter-$version.dmg"
    write_sha "$dir" "$version"
    rm -rf "$stage"
}

clone() {
    cp -R "$work/fx/$1" "$work/fx/$2"
}

run() {
    local status=0 info
    out="$("$verify" "$@" 2>&1)" || status=$?
    rc="$status"
    info="$(hdiutil info)"
    case "$info" in
        *"$mount_marker"*)
            echo "FAIL $case_name: image still mounted" >&2
            printf '%s\n' "$info" >&2
            printf '%s\n' "$out" >&2
            exit 1
            ;;
    esac
}

check() {
    local label="$1" name="$2" want="$3" pat
    shift 3
    case_name="$label/$name"
    if [ "$rc" != "$want" ]; then
        echo "FAIL $case_name: rc=$rc want=$want" >&2
        printf '%s\n' "$out" >&2
        exit 1
    fi
    for pat in "$@"; do
        if [[ "$pat" == '!'* ]]; then
            if grep -Eq -- "${pat#!}" <<<"$out"; then
                echo "FAIL $case_name: unexpected match ${pat#!}" >&2
                printf '%s\n' "$out" >&2
                exit 1
            fi
        elif ! grep -Eq -- "$pat" <<<"$out"; then
            echo "FAIL $case_name: missing match $pat" >&2
            printf '%s\n' "$out" >&2
            exit 1
        fi
    done
    echo "ok $label/$name"
    count=$((count + 1))
}

snap() {
    local f
    ls -A "$1"
    for f in "$1"/*; do
        shasum -a 256 "$f"
        xattr -l "$f"
    done
}

case_name=setup-good
fx good
good="$work/fx/good"
snap_good_before="$(snap "$good")"

case_name=pass/good
run --version 1.0.0 --source local --dir "$good"
check pass good 0 '^PASS files:' '^PASS sha256-format:' '^PASS sha256:' '^PASS mount:' '^PASS app:' \
    '^PASS bundle-id:' '^PASS version:' '^PASS build:' '^PASS archs:' '^PASS codesign:' '^PASS signature:' \
    '!^PASS download' '!^FAIL'

case_name=setup-rc
fx rc version=1.0.0-rc.2 shortver=1.0.0 build=1.0.0
run --version 1.0.0-rc.2 --source local --dir "$work/fx/rc"
check pass rc-version-strips-suffix 0 '^PASS version: 1.0.0$' '^PASS build: 1.0.0$' '!^FAIL'

case_name=setup-files
clone good files-no-dmg
rm "$work/fx/files-no-dmg/Revlimiter-1.0.0.dmg"
run --version 1.0.0 --source local --dir "$work/fx/files-no-dmg"
check files dmg-missing 1 '^FAIL files:'

clone good files-no-sha
rm "$work/fx/files-no-sha/Revlimiter-1.0.0.dmg.sha256"
run --version 1.0.0 --source local --dir "$work/fx/files-no-sha"
check files sha-missing 1 '^FAIL files:'

clone good files-dmg-link
mv "$work/fx/files-dmg-link/Revlimiter-1.0.0.dmg" "$work/fx/files-dmg-link/real.bin"
ln -s real.bin "$work/fx/files-dmg-link/Revlimiter-1.0.0.dmg"
run --version 1.0.0 --source local --dir "$work/fx/files-dmg-link"
check files dmg-symlink 1 '^FAIL files:'

clone good files-sha-dangling
rm "$work/fx/files-sha-dangling/Revlimiter-1.0.0.dmg.sha256"
ln -s nowhere "$work/fx/files-sha-dangling/Revlimiter-1.0.0.dmg.sha256"
run --version 1.0.0 --source local --dir "$work/fx/files-sha-dangling"
check files sha-dangling-symlink 1 '^FAIL files:'

clone good files-dmg-fifo
rm "$work/fx/files-dmg-fifo/Revlimiter-1.0.0.dmg"
mkfifo "$work/fx/files-dmg-fifo/Revlimiter-1.0.0.dmg"
run --version 1.0.0 --source local --dir "$work/fx/files-dmg-fifo"
check files dmg-fifo 1 '^FAIL files:'

case_name=setup-format
good_hash="$(shasum -a 256 "$good/Revlimiter-1.0.0.dmg" | cut -d' ' -f1)"
sha_path="Revlimiter-1.0.0.dmg.sha256"

clone good fmt-empty
: > "$work/fx/fmt-empty/$sha_path"
run --version 1.0.0 --source local --dir "$work/fx/fmt-empty"
check sha256-format empty-file 1 '^FAIL sha256-format:'

clone good fmt-two-lines
printf '%s  Revlimiter-1.0.0.dmg\n%s  Revlimiter-1.0.0.dmg\n' "$good_hash" "$good_hash" > "$work/fx/fmt-two-lines/$sha_path"
run --version 1.0.0 --source local --dir "$work/fx/fmt-two-lines"
check sha256-format two-lines 1 '^FAIL sha256-format:'

clone good fmt-crlf
printf '%s  Revlimiter-1.0.0.dmg\r\n' "$good_hash" > "$work/fx/fmt-crlf/$sha_path"
run --version 1.0.0 --source local --dir "$work/fx/fmt-crlf"
check sha256-format crlf 1 '^FAIL sha256-format:'

clone good fmt-name
printf '%s  Other-1.0.0.dmg\n' "$good_hash" > "$work/fx/fmt-name/$sha_path"
run --version 1.0.0 --source local --dir "$work/fx/fmt-name"
check sha256-format wrong-file-name 1 '^FAIL sha256-format:'

clone good fmt-upper
printf '%s  Revlimiter-1.0.0.dmg\n' "$(printf '%s' "$good_hash" | tr 'a-f' 'A-F')" > "$work/fx/fmt-upper/$sha_path"
run --version 1.0.0 --source local --dir "$work/fx/fmt-upper"
check sha256-format uppercase-hex 1 '^FAIL sha256-format:'

case_name=setup-sha256
clone good sha-bad
orig_byte="$(dd if="$work/fx/sha-bad/Revlimiter-1.0.0.dmg" bs=1 skip=100 count=1 2> /dev/null | xxd -p)"
new_byte="$(printf '%02x' $((0x$orig_byte ^ 1)))"
printf '%b' "\\x$new_byte" | dd of="$work/fx/sha-bad/Revlimiter-1.0.0.dmg" bs=1 seek=100 conv=notrunc 2> /dev/null
snap_bad_before="$(snap "$work/fx/sha-bad")"
run --version 1.0.0 --source local --dir "$work/fx/sha-bad"
check sha256 changed-byte 1 '^FAIL sha256:' '!(PASS|FAIL) mount'

case_name=setup-mount
clone good mount-text
echo "not a disk image" > "$work/fx/mount-text/Revlimiter-1.0.0.dmg"
write_sha "$work/fx/mount-text" 1.0.0
run --version 1.0.0 --source local --dir "$work/fx/mount-text"
check mount not-a-dmg 1 '^FAIL mount:' '!^PASS mount'

case_name=setup-app
fx app-none apps=none
run --version 1.0.0 --source local --dir "$work/fx/app-none"
check app no-app 1 '^FAIL app:'

fx app-two apps=two
run --version 1.0.0 --source local --dir "$work/fx/app-two"
check app two-apps 1 '^FAIL app:'

fx app-link apps=link
run --version 1.0.0 --source local --dir "$work/fx/app-link"
check app app-is-symlink 1 '^FAIL app:'

case_name=setup-plist
fx id-other id=com.example.other
run --version 1.0.0 --source local --dir "$work/fx/id-other"
check bundle-id different-id 1 '^FAIL bundle-id:'

fx ver-wrong shortver=2.0.0
run --version 1.0.0 --source local --dir "$work/fx/ver-wrong"
check version mismatch 1 '^FAIL version:'

fx ver-missing shortver=-
run --version 1.0.0 --source local --dir "$work/fx/ver-missing"
check version key-missing 1 '^FAIL version:'

fx build-missing build=-
run --version 1.0.0 --source local --dir "$work/fx/build-missing"
check build key-missing 1 '^FAIL build:'

fx build-abc build=abc
run --version 1.0.0 --source local --dir "$work/fx/build-abc"
check build non-numeric 1 '^FAIL build:'

case_name=setup-binary
fx archs-thin bin=thin
run --version 1.0.0 --source local --dir "$work/fx/archs-thin"
check archs arm64-only 1 '^FAIL archs:'

fx cs-tamper tamper=1
run --version 1.0.0 --source local --dir "$work/fx/cs-tamper"
check codesign modified-file 1 '^FAIL codesign:'

fx sig-none sign=0
run --version 1.0.0 --source local --dir "$work/fx/sig-none"
check signature unsigned-app 1 '^FAIL codesign:' '^FAIL signature:'

case_name=setup-usage
run
check usage no-arguments 2 'usage:'
run --source local --dir "$good"
check usage missing-version 2 'usage:'
run --version 1.0 --source local --dir "$good"
check usage short-version 2 'usage:'
run --version '1.0.0;id' --source local --dir "$good"
check usage injected-version 2 'usage:'
run --version 1.0.0 --bogus
check usage unknown-argument 2 'usage:'
run --version 1.0.0 --source local
check usage local-without-dir 2 'usage:'
run --version 1.0.0 --source local --dir "$work/does-not-exist"
check usage dir-not-found 2 'usage:'
run --version 1.0.0 --source gh --dir "$work/fx/good"
check usage dir-with-gh 2 'usage:'
run --version 1.0.0 --source local --dir "$good" --repo 'a/b;c'
check usage bad-repo 2 'usage:'

case_name=noop/dirs-unchanged
if [ "$snap_good_before" != "$(snap "$good")" ] || [ "$snap_bad_before" != "$(snap "$work/fx/sha-bad")" ]; then
    echo "FAIL $case_name" >&2
    exit 1
fi
echo "ok noop/dirs-unchanged"
count=$((count + 1))

case_name=interrupt/term-detaches
printf '#!/bin/sh\nsleep 2\nexec /usr/bin/lipo "$@"\n' > "$work/fakebin/lipo"
chmod +x "$work/fakebin/lipo"
PATH="$work/fakebin:$PATH" "$verify" --version 1.0.0 --source local --dir "$good" > "$work/interrupt.log" 2>&1 &
bg_pid=$!
seen=0
for _ in $(seq 1 150); do
    if grep -q '^PASS mount' "$work/interrupt.log"; then
        seen=1
        break
    fi
    sleep 0.2
done
[ "$seen" = 1 ]
kill -TERM "$bg_pid"
status=0
wait "$bg_pid" || status=$?
bg_pid=""
out="$(cat "$work/interrupt.log")"
rc="$status"
[ "$rc" != 0 ]
run_info="$(hdiutil info)"
case "$run_info" in
    *"$mount_marker"*)
        echo "FAIL $case_name: image still mounted" >&2
        exit 1
        ;;
esac
echo "ok interrupt/term-detaches"
count=$((count + 1))

echo "PASS $count"
