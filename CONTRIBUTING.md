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

`scripts/package.sh --version X.Y.Z` (or `X.Y.Z-rc.N`) builds the release dmg and its `.sha256` file in `dist/`; `scripts/make-icon.sh` regenerates the app icon.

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
3. Download the pre-release dmg and its `.sha256` file, run `shasum -a 256 -c Revlimiter-X.Y.Z-rc.1.dmg.sha256` (it must print `OK`), install it, and do the first launch as the README describes.
4. Optionally delete the test pre-release and its tag: `gh release delete vX.Y.Z-rc.1 --cleanup-tag`. If the test found a problem, fix it and push `-rc.2` instead.
5. Set the date: change the heading to `## [X.Y.Z] - YYYY-MM-DD` and merge it. The official release fails on an undated heading.
6. Push the official tag from `main`. First run `git switch main && git pull --ff-only origin main`, and check with `git log -1 --oneline` that HEAD is the commit you just merged. Then run `git tag vX.Y.Z && git push origin vX.Y.Z`.

The official tag publishes immediately. There is no draft step, and the release becomes the "latest" one as soon as CI finishes.

## Reporting security problems

Do not use public issues. See [SECURITY.md](SECURITY.md).
