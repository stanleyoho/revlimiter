#!/usr/bin/env bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
cd "$work"

# Keep Git configuration, caches, and publisher scratch files inside the test.
export HOME="$work/home" XDG_CONFIG_HOME="$work/home" TMPDIR="$work"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=file
export GIT_TEMPLATE_DIR="$work/template"
export LC_ALL=C

case_name=setup
count=0
trap 'echo "FAIL $case_name" >&2; exit 1' ERR
mkdir "$HOME" "$GIT_TEMPLATE_DIR"

pass() {
    echo "ok $case_name"
    count=$((count + 1))
}

make_cask="$scripts_dir/make-cask.sh"
publish_cask="$scripts_dir/publish-cask.sh"
sha=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb

case_name=make-cask
"$make_cask" --version 1.0.0 --sha256 "$sha" > cask
grep -qx 'cask "revlimiter" do' cask
grep -qx '  version "1.0.0"' cask
grep -qx "  sha256 \"$sha\"" cask
pass

case_name=make-cask-invalid
for bad_version in 1.0.0-rc.1 1.0 '1.0.0;id'; do
    status=0
    "$make_cask" --version "$bad_version" --sha256 "$sha" > stdout 2> stderr || status=$?
    [[ "$status" == 1 && ! -s stdout && -s stderr ]]
done
for bad_sha in "${sha%?}" "A${sha%?}"; do
    status=0
    "$make_cask" --version 1.0.0 --sha256 "$bad_sha" > stdout 2> stderr || status=$?
    [[ "$status" == 1 && ! -s stdout && -s stderr ]]
done
pass

# Use a non-main default branch so the test also catches a hard-coded push ref.
remote="$work/tap.git"
git init -q --bare -b stable "$remote"
git clone -q "$remote" seed 2> stderr
git -C seed -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C seed push -q origin stable

tap_head() {
    git -C "$remote" rev-parse stable
}

checksum() {
    printf '%s  Revlimiter-%s.dmg\n' "$sha" "$1" > checksum
}

publish() {
    "$publish_cask" --version "$1" --sha256-file "$2" --tap-remote "$remote" > stdout 2> stderr
}

case_name=first-publish
checksum 1.0.0
publish 1.0.0 checksum
[[ $(cat stdout) == 'published 1.0.0' ]]
[[ $(git -C "$remote" log -1 --format='%s|%an|%ae' stable) == 'revlimiter 1.0.0|github-actions[bot]|41898283+github-actions[bot]@users.noreply.github.com' ]]
git -C "$remote" show stable:Casks/revlimiter.rb > published
cmp -s cask published
pass

case_name=unchanged
before=$(tap_head)
publish 1.0.0 checksum
[[ $(cat stdout) == unchanged && $(tap_head) == "$before" ]]
pass

case_name=newer
checksum 1.0.1
publish 1.0.1 checksum
[[ $(cat stdout) == 'published 1.0.1' && $(tap_head) != "$before" ]]
git -C "$remote" show stable:Casks/revlimiter.rb > published
grep -qx '  version "1.0.1"' published
pass

before=$(tap_head)
ln -s missing dangling
mkdir directory
mkfifo fifo
printf 'bad  Revlimiter-1.0.9.dmg\n' > malformed
printf '%s  Wrong.dmg\n' "$sha" > wrong-filename
printf '%s  Revlimiter-1.0.9.dmg\n\n' "$sha" > multiline
printf '%s  Revlimiter-1.0.9.dmg\0\n' "$sha" > nul
for file in missing dangling directory fifo malformed wrong-filename multiline nul; do
    case_name="sha-$file"
    if [[ "$file" == dangling ]]; then
        case_name='sha-dangling-symlink'
    fi
    status=0
    publish 1.0.9 "$file" || status=$?
    [[ "$status" == 1 && $(tap_head) == "$before" ]]
    pass
done

case_name='push-rejected'
checksum 1.0.9
mkdir -p "$remote/hooks"
printf '#!/bin/sh\nexit 1\n' > "$remote/hooks/pre-receive"
chmod +x "$remote/hooks/pre-receive"
status=0
publish 1.0.9 checksum || status=$?
[[ "$status" != 0 && $(tap_head) == "$before" ]]
grep -q 'pre-receive hook declined' stderr
rm "$remote/hooks/pre-receive"
pass

case_name=older-skipped
checksum 1.0.10
publish 1.0.10 checksum
before=$(tap_head)
checksum 1.0.9
publish 1.0.9 checksum
[[ $(cat stdout) == 'skipped: tap has 1.0.10' && $(tap_head) == "$before" ]]
pass

case_name=unparseable-tap
git -C seed pull -q --ff-only
printf 'cask "revlimiter" do\nend\n' > seed/Casks/revlimiter.rb
git -C seed -c user.name=t -c user.email=t@t commit -qam 'unparseable fixture'
git -C seed push -q
before=$(tap_head)
status=0
publish 1.0.9 checksum || status=$?
[[ "$status" == 1 && $(tap_head) == "$before" ]]
pass

case_name=pre-release
"$publish_cask" --version 1.0.0-rc.1 --sha256-file missing --tap-remote missing > stdout 2> stderr
[[ $(cat stdout) == 'skipped: pre-release' ]]
pass

case_name='publish-invalid-version'
status=0
publish '1.0' checksum || status=$?
[[ "$status" == 1 && $(tap_head) == "$before" ]]
grep -q 'version must look like' stderr
pass

case_name=ssh-key-missing
unset HOMEBREW_TAP_DEPLOY_KEY
ssh_remote=git@github.com:stanleyoho/homebrew-tap.git
"$publish_cask" --version 1.0.9 --sha256-file checksum --tap-remote "$ssh_remote" > stdout 2> stderr
grep -q '^::warning::.*cask was not updated' stdout
HOMEBREW_TAP_DEPLOY_KEY='' "$publish_cask" --version 1.0.9 --sha256-file checksum --tap-remote "$ssh_remote" > stdout 2> stderr
grep -q '^::warning::.*cask was not updated' stdout
pass

case_name='remote-missing'
status=0
"$publish_cask" --version 1.0.9 --sha256-file checksum --tap-remote "$work/missing" > stdout 2> stderr || status=$?
[[ "$status" != 0 ]]
pass

echo "PASS $count"
