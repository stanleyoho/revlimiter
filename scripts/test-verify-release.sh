#!/usr/bin/env bash
set -euo pipefail
unset CDPATH

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$scripts_dir/.." && pwd)"
verify="$scripts_dir/verify-release.sh"
plistbuddy=/usr/libexec/PlistBuddy
work="$(mktemp -d)"
export TMPDIR="$work"
bg_pid=""

own_images() {
    local plist="$work/images.plist" n=0 path dev
    /usr/bin/hdiutil info -plist > "$plist" 2>/dev/null || return 1
    while path="$("$plistbuddy" -c "Print :images:$n:image-path" "$plist" 2>/dev/null)"; do
        case "${path#/private}" in
            "${work#/private}"/*)
                dev="$("$plistbuddy" -c "Print :images:$n:system-entities:0:dev-entry" "$plist" 2>/dev/null || true)"
                printf '%s|%s\n' "$dev" "$path"
                ;;
        esac
        n=$((n + 1))
    done
}

detach_own_images() {
    local entry dev
    while IFS= read -r entry; do
        dev="${entry%%|*}"
        [ -n "$dev" ] || continue
        /usr/bin/hdiutil detach "$dev" > /dev/null 2>&1 \
            || { sleep 1; /usr/bin/hdiutil detach "$dev" > /dev/null 2>&1; } \
            || /usr/bin/hdiutil detach -force "$dev" > /dev/null 2>&1 \
            || true
    done < <(own_images)
}

cleanup() {
    if [ -n "$bg_pid" ]; then
        kill "$bg_pid" 2>/dev/null || true
    fi
    detach_own_images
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
mkdir "$work/fx"

fake() {
    mkdir -p "$work/fb-$1"
    cat > "$work/fb-$1/$1"
    chmod +x "$work/fb-$1/$1"
}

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
    local version=1.0.0 shortver=1.0.0 build=7 id="$repo_id" bin=uni sign=1 tamper=0 apps=one ident=""
    for kv in "$@"; do
        case "$kv" in
            version=*) version="${kv#*=}" ;;
            shortver=*) shortver="${kv#*=}" ;;
            build=*) build="${kv#*=}" ;;
            id=*) id="${kv#*=}" ;;
            bin=*) bin="${kv#*=}" ;;
            sign=*) sign="${kv#*=}" ;;
            ident=*) ident="${kv#*=}" ;;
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
        one|two|hidden)
            app="$stage/Revlimiter.app"
            make_app "$app" "$shortver" "$build" "$id" "$bin"
            if [ -n "$ident" ]; then
                codesign --force -s - -i "$ident" "$app" > /dev/null 2>&1
            else
                codesign --force -s - "$app" > /dev/null 2>&1
            fi
            if [ "$sign" = 0 ]; then
                codesign --remove-signature "$app" > /dev/null 2>&1
            fi
            if [ "$tamper" = 1 ]; then
                echo tamper >> "$app/Contents/Resources/data.txt"
            fi
            if [ "$apps" = two ]; then
                cp -R "$app" "$stage/Other.app"
            fi
            if [ "$apps" = hidden ]; then
                cp -R "$app" "$stage/.Helper.app"
            fi
            ;;
    esac
    hdiutil create -quiet -srcfolder "$stage" -volname Revlimiter -format UDZO -ov "$dir/Revlimiter-$version.dmg"
    detach_own_images
    write_sha "$dir" "$version"
    rm -rf "$stage"
}

clone() {
    cp -R "$work/fx/$1" "$work/fx/$2"
}

assert_no_images() {
    local left
    if ! left="$(own_images)"; then
        echo "FAIL $case_name: cannot read hdiutil info" >&2
        exit 1
    fi
    if [ -n "$left" ]; then
        echo "FAIL $case_name: image still mounted" >&2
        printf '%s\n' "$left" >&2
        printf '%s\n' "$out" >&2
        exit 1
    fi
}

run() {
    local status=0
    detach_own_images
    out="$("$verify" "$@" 2>&1)" || status=$?
    rc="$status"
    assert_no_images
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

clone good fmt-nul
printf '%s  Revlimiter-1.0.0.dmg\0' "$good_hash" > "$work/fx/fmt-nul/$sha_path"
run --version 1.0.0 --source local --dir "$work/fx/fmt-nul"
check sha256-format nul-byte 1 '^FAIL sha256-format:'

case_name=setup-sha256
clone good sha-bad
orig_byte="$(dd if="$work/fx/sha-bad/Revlimiter-1.0.0.dmg" bs=1 skip=100 count=1 2> /dev/null | xxd -p)"
new_byte="$(printf '%02x' $((0x$orig_byte ^ 1)))"
printf '%b' "\\x$new_byte" | dd of="$work/fx/sha-bad/Revlimiter-1.0.0.dmg" bs=1 seek=100 conv=notrunc 2> /dev/null
snap_bad_before="$(snap "$work/fx/sha-bad")"
run --version 1.0.0 --source local --dir "$work/fx/sha-bad"
check sha256 changed-byte 1 '^FAIL sha256:' '!(PASS|FAIL) mount'

fake shasum <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$SHASUM_LOG"
exec /usr/bin/shasum "$@"
EOF
: > "$work/shasum.log"
SHASUM_LOG="$work/shasum.log" PATH="$work/fb-shasum:$PATH" run --version 1.0.0 --source local --dir "$good"
check sha256 hashes-private-copy 0 '^PASS sha256:'
if [ ! -s "$work/shasum.log" ] || grep -qF "$good" "$work/shasum.log" || grep -qv " $work/verify-release\." "$work/shasum.log"; then
    echo "FAIL sha256/hashes-private-copy: $(cat "$work/shasum.log")" >&2
    exit 1
fi

case_name=setup-mount
clone good mount-text
echo "not a disk image" > "$work/fx/mount-text/Revlimiter-1.0.0.dmg"
write_sha "$work/fx/mount-text" 1.0.0
run --version 1.0.0 --source local --dir "$work/fx/mount-text"
check mount not-a-dmg 1 '^FAIL mount:' '!^PASS mount'

fake hdiutil <<'EOF'
#!/bin/sh
if [ "$1" = detach ]; then exit 1; fi
exec /usr/bin/hdiutil "$@"
EOF
case_name=mount/detach-fails
status=0
detach_own_images
out="$(PATH="$work/fb-hdiutil:$PATH" "$verify" --version 1.0.0 --source local --dir "$good" 2>&1)" || status=$?
rc="$status"
stuck="$(printf '%s\n' "$out" | sed -n 's/^PASS mount: //p')"
[ -n "$stuck" ]
/usr/bin/hdiutil detach "$stuck" > /dev/null 2>&1 || /usr/bin/hdiutil detach -force "$stuck" > /dev/null 2>&1
rm -rf "${stuck%/mnt}"
check mount detach-fails 1 '^FAIL detach:' '!all checks passed'
assert_no_images

case_name=setup-app
fx app-none apps=none
run --version 1.0.0 --source local --dir "$work/fx/app-none"
check app no-app 1 '^FAIL app:'

fx app-two apps=two
run --version 1.0.0 --source local --dir "$work/fx/app-two"
check app two-apps 1 '^FAIL app:'

fx app-hidden apps=hidden
run --version 1.0.0 --source local --dir "$work/fx/app-hidden"
check app hidden-second-app 1 '^FAIL app:'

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

fx sig-ident ident=com.example.other
run --version 1.0.0 --source local --dir "$work/fx/sig-ident"
check signature identifier-mismatch 1 '^PASS codesign:' '^FAIL signature:'

case_name=setup-curl
fake curl <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$CURL_LOG"
exit 22
EOF
: > "$work/curl.log"
CURL_LOG="$work/curl.log" PATH="$work/fb-curl:$PATH" run --version 1.0.0 --source curl
check download curl-ignores-curlrc 1 '^FAIL download:'
if [ "$(head -1 "$work/curl.log")" != "-q" ]; then
    echo "FAIL download/curl-ignores-curlrc: first argument is not -q" >&2
    exit 1
fi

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
fake lipo <<'EOF'
#!/bin/sh
sleep 2
exec /usr/bin/lipo "$@"
EOF
detach_own_images
PATH="$work/fb-lipo:$PATH" "$verify" --version 1.0.0 --source local --dir "$good" > "$work/interrupt.log" 2>&1 &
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
assert_no_images
echo "ok interrupt/term-detaches"
count=$((count + 1))

case_name=interrupt/download-cleans
fake gh <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
    if [ "$1" = -D ]; then dest="$2"; fi
    shift
done
echo partial > "$dest/Revlimiter-1.0.0.dmg"
sleep 2
exit 1
EOF
PATH="$work/fb-gh:$PATH" "$verify" --version 1.0.0 --source gh > "$work/dl.log" 2>&1 &
bg_pid=$!
seen=0
for _ in $(seq 1 100); do
    if compgen -G "$work/verify-release.*/Revlimiter-1.0.0.dmg" > /dev/null; then
        seen=1
        break
    fi
    sleep 0.1
done
[ "$seen" = 1 ]
kill -TERM "$bg_pid"
status=0
wait "$bg_pid" || status=$?
bg_pid=""
out="$(cat "$work/dl.log")"
rc="$status"
if [ "$rc" != 143 ] || compgen -G "$work/verify-release.*" > /dev/null; then
    echo "FAIL $case_name: rc=$rc" >&2
    ls "$work" >&2
    exit 1
fi
echo "ok interrupt/download-cleans"
count=$((count + 1))

detach_own_images
case_name=final
out=""
assert_no_images
echo "PASS $count"
