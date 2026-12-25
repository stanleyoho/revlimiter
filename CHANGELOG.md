# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-25

### Added

- Claude Code five-hour and weekly usage with reset times. Turn on **Show Claude usage** in Settings; Revlimiter adds itself to the status line in `~/.claude/settings.json`, keeps your current status line working, and restores the file when you turn it off. Numbers refresh while you use Claude Code.
- Turn off **Show menu bar icon** to open the panel from the floating pill alone. The icon returns if you hide the pill too.

### Changed

- Gemini usage now comes from the official Antigravity CLI (`agy`). If you only have the Antigravity app, install the CLI separately after upgrading and run `agy` to sign in.

## [1.0.1] - 2026-12-24

### Fixed

- Fixed a crash on launch in version 1.0.0.

## [1.0.0] - 2026-12-24

### Added

- First public release.
- Homebrew installation from the `stanleyoho/tap` tap.
- Daily update checks through GitHub Releases with a panel download link, one notification per new version, and a version display and opt-out in Settings.
- Insights window (off until you turn it on): per-agent usage history and habits for Claude Code, Codex and Gemini (Antigravity), with Usage, Calendar, Insights and Fun stats tabs. It reads your local agent logs on this Mac only, keeps results in memory and uploads nothing.
- Settings to hide usage in the menu bar or turn off individual services.
- English and Traditional Chinese interface, following your macOS language.
- Menu bar summary of your Codex and Gemini (Antigravity) usage; click it for each limit and when it resets.
- Floating pill showing each provider's brand icon and highest usage percentage; drag it anywhere, click it for a detail panel.
- Notifications when a Codex or Gemini limit crosses your warning or critical threshold.
- Universal app (Apple silicon and Intel) for macOS 14 and later.

### Fixed

- Revlimiter runs as a single instance per user. Opening another copy brings back the running app’s floating pill.
- Codex log fallback shows the log's timestamp, dims stale usage, and suppresses threshold notifications for stale data.
- Codex shows “Not set up on this Mac” when credentials are missing and no usage data is available.
- Reset countdowns use localized time units.
- VoiceOver can read the menu bar usage summary and identify the Settings and Insights buttons.

### Removed

- Claude Code usage limits shown in v1.0.0-rc.1. Insights still reads local Claude Code logs when enabled.

[1.1.0]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.1.0
[1.0.1]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.0.1
[1.0.0]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.0.0
