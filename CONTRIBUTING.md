# Contributing to Revlimiter

Issues and pull requests are welcome.

## Build and test

Requires macOS 14+ and a Swift 6 toolchain.

```sh
swift build
swift test
scripts/bundle.sh          # builds build/Revlimiter.app
open build/Revlimiter.app
```

`scripts/package.sh --version X.Y.Z` (or `X.Y.Z-rc.N`) builds the release dmg and its `.sha256` file in `dist/`; `scripts/make-icon.sh` regenerates the app icon. `scripts/test-verify-release.sh` runs the offline self-test of the release verification script.

## Rules

- Zero warnings: `swift build` and `swift test` must finish without compiler warnings.
- No third-party dependencies. Use the Swift standard library and Apple frameworks only.
- Tests use Swift Testing (`import Testing`, `@Test`). Add or update tests with your change, and keep `swift test` green.
- Open pull requests against `main`. Keep each one focused, and describe what changed and why.
- Never paste tokens, `auth.json` contents, keychain contents or logs that include authorization headers into an issue, pull request or test fixture. Redact them first.

## Releasing

Releases are built by CI when you push a tag. Test with a release candidate first.

1. Write the CHANGELOG section under `## [X.Y.Z] - Unreleased`, and merge it to `main`.
2. Push a release candidate tag from `main`. First run `git switch main && git pull --ff-only origin main`, and check with `git log -1 --oneline` that HEAD is the commit you just merged. Then run `git tag vX.Y.Z-rc.1 && git push origin vX.Y.Z-rc.1`. CI publishes a public GitHub pre-release with `Revlimiter-X.Y.Z-rc.1.dmg` and its `.sha256`. It is never marked "latest".
3. Run `scripts/verify-release.sh --version X.Y.Z-rc.N`. It downloads the pre-release dmg and its `.sha256` file into a temporary folder and checks the sha256, the version, the build number, the architectures and the code signature. It exits 0 only when every check passes, and the downloaded files stay in the folder printed on the `PASS download:` line.
4. Quit any other running copies of Revlimiter, including locally built development versions. Mount the downloaded release candidate DMG and copy its app to a temporary directory in the same shell with `T=$(mktemp -d)` and `ditto "/Volumes/<mount point>/Revlimiter.app" "$T/Revlimiter.app"`, substituting the actual mount point. Launch the temporary copy with `open "$T/Revlimiter.app"`. For the first launch of the unnotarized app, follow the Gatekeeper steps in the [README First launch](README.md#first-launch) for this temporary copy, or run `xattr -dr com.apple.quarantine "$T/Revlimiter.app"` on the verified copy and open it again. Run `pgrep -fl "$T/Revlimiter.app/Contents/MacOS/Revlimiter"` to confirm that this copy is running. After 60 seconds, repeat the process check and confirm that its menu bar icon is visible and no new `Revlimiter-*.ips` crash reports have appeared in `~/Library/Logs/DiagnosticReports/` since launch. Check the CI-built app itself, because a locally built app can behave differently from the CI build. Quit the temporary copy, confirm it has exited, delete its temporary directory, and eject the DMG. Using a temporary directory keeps the release candidate out of `/Applications` so the Homebrew installation in step 9 can proceed.
5. Optionally delete the test pre-release and its tag: `gh release delete vX.Y.Z-rc.1 --cleanup-tag`. If the test found a problem, fix it and push `-rc.2` instead.
6. Set the date: change the heading to `## [X.Y.Z] - YYYY-MM-DD` and merge it. The official release fails on an undated heading.
7. Push the official tag from `main`. First run `git switch main && git pull --ff-only origin main`, and check with `git log -1 --oneline` that HEAD is the commit you just merged. Then run `git tag vX.Y.Z && git push origin vX.Y.Z`.
8. After CI finishes the official release, run `scripts/verify-release.sh --version X.Y.Z --source curl`. It downloads without logging in and verifies the same checks again. It succeeds only once the repository is public.
9. Verify the official release through the Homebrew tap using these commands.

   ```sh
   brew trust stanleyoho/tap
   brew install --cask stanleyoho/tap/revlimiter
   brew audit --cask stanleyoho/tap/revlimiter
   brew style --cask stanleyoho/tap/revlimiter
   HOMEBREW_NO_AUTOREMOVE=1 brew uninstall --cask revlimiter
   ```

   Without `HOMEBREW_NO_AUTOREMOVE=1`, Homebrew also removes formulae that are no longer needed as dependencies. Uninstalling quits other running copies of Revlimiter with the same bundle ID, including a locally built development version. The notability and notarization checks in `brew audit --new` apply to submissions to the official Homebrew repository and do not block releases through this tap.

The official tag publishes immediately. There is no draft step, and the release becomes the "latest" one as soon as CI finishes.

Push one tag at a time. Pushing several tags in quick succession can cancel a queued release run. If a run is canceled, open it in Actions and select **Re-run all jobs**.

### Homebrew tap setup

1. Create the public repository `stanleyoho/homebrew-tap`.
2. Generate a dedicated deploy key with `ssh-keygen -t ed25519`. Use an empty passphrase so Actions can use it without an interactive prompt.
3. Add the public key as a deploy key **with write access** on `stanleyoho/homebrew-tap` only.
4. Add the private key as the Actions secret `HOMEBREW_TAP_DEPLOY_KEY` on `stanleyoho/revlimiter`.

Official tags update the tap automatically after the release assets are uploaded. Release candidate tags skip the tap step. If the secret is missing, the step emits a warning and the release job still succeeds.

To retry a tap update, supply the deploy key through the `HOMEBREW_TAP_DEPLOY_KEY` environment variable and download the checksum file from the official release. A locally rebuilt DMG can have a different checksum, so do not use a checksum generated by a local build in `dist/`. The publisher is idempotent.

```sh
gh release download vX.Y.Z -R stanleyoho/revlimiter -p 'Revlimiter-X.Y.Z.dmg.sha256' -D dist --clobber &&
scripts/publish-cask.sh --version X.Y.Z \
  --sha256-file dist/Revlimiter-X.Y.Z.dmg.sha256 \
  --tap-remote git@github.com:stanleyoho/homebrew-tap.git
```

## Walkthrough environment

- `gh auth status` must show a logged-in account.
- Real data is the release already published on GitHub. The script downloads it read-only into a temporary folder, so nothing needs restoring.
- Main flows:
  1. `scripts/verify-release.sh --version 1.0.0-rc.1` prints PASS for every check from `files` to `signature` and exits 0.
  2. Copy the two files from flow 1 into a new temporary folder, change one byte of the dmg, then run `scripts/verify-release.sh --version 1.0.0-rc.1 --source local --dir <that folder>`. It prints `FAIL sha256`, exits 1 and does not mount the image.
  3. `scripts/verify-release.sh --version 1.0.0-rc.99` prints `FAIL download` and exits 1.
  4. `scripts/test-verify-release.sh` ends with a `PASS <n>` line and exits 0.
- There are no truncation exceptions.

### Menu bar icon

1. Enable the floating pill, then turn off **Show menu bar icon** in Settings. Check that only the pill remains and click it to open the panel. Quit and relaunch to verify the icon stays hidden.
2. Enable **Show menu bar icon** and check that the same usage or RL icon returns.
3. Hide the icon again, then turn off **Show floating pill**. Check that the icon returns automatically.
4. Command-drag the icon out of the menu bar. Verify that Revlimiter keeps running and click the visible pill to open the panel.

### Gemini usage

Quit other running builds and back up `~/Library/Application Support/Revlimiter/snapshots.json` first. All builds share this file. Restore the backup after quitting the test build. Use a separate test account for sign-in checks. Restart the test build between cases.

1. With Antigravity closed and agy signed in, compare both percentages and reset times with `agy usage --json`.
2. Move agy out of all three search locations (`~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`) and start with no snapshot. Check for a dash and the installation prompt.
3. Restore agy in a fresh macOS account before signing in. Check for the Terminal sign-in prompt.
4. With agy unavailable, copy a legacy snapshot containing five Gemini rows and a PRO badge into the shared location. Check that Gemini shows the installation prompt without the old rows, percentage or badge.

### Panel screenshots

Build the debug executable and render the provider section from
`scripts/fixtures/panel-snapshots.json`. Use the fixture's fixed
`REVLIMITER_RENDER_NOW` value to reproduce countdowns and elapsed-window markers.

```sh
swift build &&
shots=$(mktemp -d) &&
REVLIMITER_RENDER_PANEL="$shots" \
REVLIMITER_RENDER_SNAPSHOTS=scripts/fixtures/panel-snapshots.json \
REVLIMITER_RENDER_LOCALE=en \
REVLIMITER_RENDER_NOW=2026-12-24T06:00:00Z .build/debug/Revlimiter &&
ls "$shots"
```

The output directory contains `panel-light.png` and `panel-dark.png`, each 680 pixels wide.
Set `REVLIMITER_RENDER_LOCALE=zh-Hant` for Traditional Chinese or omit the variable
to use the first supported language in macOS language preferences. The renderer uses
English if none match. Snapshot labels and notes keep their stored wording.
Use `scripts/fixtures/panel-snapshots-edge.json` with the same render time to
check a full limit, an expired limit, and a provider with no snapshot.

## Reporting security problems

Do not use public issues. See [SECURITY.md](SECURITY.md).

## Claude Code smoke test

Quit only your test instance between runs. Set `export CFFIXED_USER_HOME="$(mktemp -d)"` and `export HOME="$CFFIXED_USER_HOME"` in a fresh shell. Launch the test binary directly from that shell and verify its settings path points inside this directory.

1. Create `$HOME/.claude/settings.json` with `{"statusLine":{"type":"command","command":"cat"}}`. Save a separate copy. Enable **Show Claude usage**. Compare the backup and command, then check the waiting card above Codex.
2. Create an empty transcript in the temporary home. Pipe JSON with `session_id`, its absolute `transcript_path` and `rate_limits` into the installed command using that HOME. Give `five_hour` and `seven_day` numeric `used_percentage` and future Unix `resets_at` values. Check byte-identical output and two rows within 30 seconds.
3. Disable the toggle and compare settings with the copy using `cmp`. Verify the panel, menu bar and pill omit Claude after disabling and after a restart in the same isolated home.
4. Replace the temporary settings with invalid JSON. Try enabling again. Check the error, the off switch and unchanged bytes.
