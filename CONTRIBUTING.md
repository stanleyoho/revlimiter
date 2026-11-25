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

`scripts/package.sh --version X.Y.Z` builds the release dmg and its `.sha256` file in `dist/`; `scripts/make-icon.sh` regenerates the app icon.

## Rules

- Zero warnings: `swift build` and `swift test` must finish without compiler warnings.
- No third-party dependencies. Use the Swift standard library and Apple frameworks only.
- Tests use Swift Testing (`import Testing`, `@Test`). Add or update tests with your change, and keep `swift test` green.
- Open pull requests against `main`. Keep each one focused, and describe what changed and why.
- Never paste tokens, `auth.json` contents, keychain contents or logs that include authorization headers into an issue, pull request or test fixture. Redact them first.

## Reporting security problems

Do not use public issues. See [SECURITY.md](SECURITY.md).
