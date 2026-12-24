<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Revlimiter icon">
</p>

<h1 align="center">Revlimiter</h1>

<p align="center">Know when you're near the redline: Claude Code, Codex and Gemini (via Antigravity) usage limits in your macOS menu bar.</p>

<p align="center">English | <a href="README.zh-TW.md">繁體中文</a></p>

<p align="center">
  <a href="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml"><img src="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/stanleyoho/revlimiter/releases/latest"><img src="https://img.shields.io/github/v/release/stanleyoho/revlimiter" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey" alt="macOS 14+">
</p>

[Install](#install) · [First launch](#first-launch) · [Privacy](#privacy--security) · [Build](#build-from-source) · [FAQ](#faq)

> [!NOTE]
> Release builds are ad-hoc signed and **not notarized** by Apple, so macOS blocks the first launch. Follow [First launch](#first-launch); you only do it once.

## Features

- Shows your Claude Code (opt-in), Codex and Gemini (Antigravity) usage limits at a glance, with how much of each limit is used and when it resets.
- Menu bar item with a coloured dot per provider followed by its 5-hour and weekly percentages (for example `6/45`); click it for the detail panel.
- Floating pill you can drag anywhere on screen; click it to open or close the same panel.
- Notifications when a limit crosses your warning or critical threshold (both adjustable).
- Optional **Insights** window with usage history and habits (tokens over 30 days, streaks, a 26-week heatmap, tool success rate, busiest hours) for Claude Code, Codex and Gemini (Antigravity). Off by default; it reads your local agent logs only after you turn it on.
- Optional launch at login.
- Universal app (Apple silicon and Intel), macOS 14 or later, no third-party dependencies.
- English and Traditional Chinese interface (follows your macOS language).

## Supported providers

| Provider | What it shows | What it needs |
|----------|---------------|---------------|
| Claude Code | Five-hour and weekly usage and reset times | A subscription and **Show Claude usage** enabled |
| Codex | Codex rate limits, plan badge | Codex CLI signed in with a ChatGPT account (`~/.codex/auth.json`). If the sign-in has expired, it falls back to the last numbers in the Codex session logs (`~/.codex/sessions/`). |
| Gemini (via Antigravity) | Five-hour and weekly usage and reset times | Antigravity CLI (agy) 1.5.22 or later, signed in |

Codex shows “Not set up on this Mac” when setup is missing. The Gemini card tells you when to install, sign in to or update agy.

## Install

**Homebrew**

Homebrew requires you to trust third-party taps. Run the trust command once, then install Revlimiter.

```sh
brew trust stanleyoho/tap
brew install --cask stanleyoho/tap/revlimiter
```

Complete the one-time steps in [First launch](#first-launch) after installing.

**DMG**

1. Go to the [latest release](https://github.com/stanleyoho/revlimiter/releases/latest) and download `Revlimiter-<version>.dmg`, for example `Revlimiter-1.0.0.dmg` (macOS 14 or later, Apple silicon or Intel).
2. Open the dmg and drag Revlimiter to **Applications**.
3. Do the one-time steps in [First launch](#first-launch).

To check the download, put the `.sha256` file from the same release next to the dmg and run:

```sh
cd ~/Downloads
shasum -a 256 -c Revlimiter-1.0.0.dmg.sha256
```

It prints `Revlimiter-1.0.0.dmg: OK` when the file is intact. Replace `1.0.0` with the version you downloaded.

Releases tagged `-rc` (for example `v1.0.0-rc.1`) are pre-release test builds. Normal users should take the latest release.

## First launch

Revlimiter is **not notarized** yet, so macOS shows a warning the first time. This is expected for an unsigned app, not a sign of a bad download.

**macOS 15 and later**

1. Open Revlimiter from Applications. When macOS warns that it cannot verify the app, click **Done** (or **Cancel**), not **Move to Trash**.
2. Open **System Settings → Privacy & Security**, scroll to **Security**, and click **Open Anyway** next to Revlimiter.
3. Confirm with your password or Touch ID, then click **Open**.

The Open Anyway button appears for about an hour after the blocked launch. If it is gone, open the app again.

**macOS 14**

Control-click Revlimiter in Applications, choose **Open**, then click **Open** again.

**If neither works** (for example "Revlimiter is damaged and can't be opened"), clear the quarantine flag in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/Revlimiter.app
```

Only run this on an app you downloaded from this project's Releases page. It turns off a macOS safety check for that app.

**Then, on first run:**

- **Notifications.** macOS asks whether Revlimiter may send notifications. Allow it if you want threshold alerts.

## Usage

Revlimiter has no Dock icon. It lives in two places:

- **Menu bar item.** Shows a coloured dot per provider, followed by that provider's highest 5-hour and highest weekly percentages (for example `6/45`); a provider with only one of the two shows just that one. The numbers are tinted when they cross your warning or critical threshold. Click it to open the detail panel with each limit and its reset time.
- **Floating pill.** A small bar with each provider's icon and its highest usage. Drag it to move it; click it to open or close the panel. You can turn it off in Settings.

In the panel, the gear opens **Settings**:

- Warning and critical thresholds (notifications fire when a limit crosses them).
- **Turn on Insights:** the switch for the Insights window (off by default).
- Launch at login.
- Show or hide the floating pill, and reset its position to the top right.
- **Menu bar:** Turn off **Show menu bar icon** to hide the icon and click the floating pill to open the panel. If you hide the pill too, the icon returns automatically. **Show usage in menu bar**, plus one switch per service. A service you turn off is also hidden from the floating pill; its panel card and notifications stay. While the menu bar icon is shown, it displays the RL icon if usage is off or every service is off.

The panel's chart button opens **Insights**, a separate window with a switcher for Claude Code, Codex and Gemini (Antigravity) and four tabs: **Usage**, **Calendar**, **Insights** and **Fun stats**. It is off until you press **Enable** in the window or turn on **Turn on Insights** in Settings. It scans the logs when it opens and every 5 minutes while it stays open. Gemini only records when and where you used it, so token and tool numbers show "Not provided". Turning the switch off in Settings returns the window to the opt-in screen.

Sign in to Codex CLI. For Gemini, install the official CLI with `curl -fsSL https://antigravity.google/cli/install.sh | bash` or `brew install --cask antigravity-cli`, then run `agy` to sign in. Revlimiter runs `agy usage --json` every five minutes. The Antigravity app can stay closed.

### Claude Code

In Settings, turn on **Show Claude usage**, then use Claude Code once. Revlimiter checks local samples every 30 seconds. Only Claude Code activity refreshes the numbers. The status line does not supply a Fable weekly limit or plan name. Within one reset period the highest reported percentage wins, so a mid-period reduction may take until reset to appear.

**Still missing?** Check your subscription and trust the project folder. Check for `disableAllHooks`, a project-specific `statusLine` or a custom `CLAUDE_CONFIG_DIR`. Automatic setup uses the default user configuration.

Revlimiter reads and edits `~/.claude/settings.json`, backs it up to `settings.json.before-revlimiter` (with a timestamp on collision), saves restore data in `revlimiter-restore.json` and installs `revlimiter-statusline.sh` alongside it. The script checks the transcript modification time and forwards stdin to your original command. It stores the format version, sample time and `rate_limits` under `~/Library/Application Support/Revlimiter/claude-usage/` using the session ID as the filename. Revlimiter reads those files and refreshes `active`. Claude usage collection reads no login token and makes no request to Anthropic.

Turn the switch off before uninstalling. For manual cleanup, compare the backup with current settings and restore just the original `statusLine` (remove it if previously absent). Check that no command references the script, then delete the script, restore file and usage directory. Delete backups once you no longer need them. Without a fresh marker the script stops saving samples after 24 hours.

## Privacy & security

Revlimiter has no server, no account and no telemetry. The source is open to audit.

**Network.** Revlimiter contacts these hosts directly:

- `chatgpt.com` (`/backend-api/wham/usage`) for Codex usage.
- `api.github.com` (`/repos/stanleyoho/revlimiter/releases/latest`) once a day for update checks. You can turn this off in Settings.

**What it reads:**

- `~/.codex/auth.json`.
- `~/.codex/sessions/` logs (fallback only).
- Only with **Show Claude usage** enabled: `~/.claude/settings.json` and `~/Library/Application Support/Revlimiter/claude-usage/`. The status line script checks the transcript modification time without reading the contents.
- Only when Insights is turned on: `~/.claude/projects/` (Claude Code session logs), `~/.codex/sessions/` (Codex session logs) and `~/.gemini/antigravity-cli/` (Antigravity history). From these it reads only timestamps, token counts, model names, tool names and results, project folders, app versions and compaction markers. Conversation text is never kept or logged. Everything is computed on this Mac, held in memory and never uploaded or written to disk.
- Gemini usage comes from the official `agy` command’s standard output. Revlimiter does not read its sign-in files.

**What it writes:**

- Only with **Show Claude usage** enabled: `~/.claude/settings.json`, `~/.claude/settings.json.before-revlimiter*`, `~/.claude/revlimiter-restore.json`, `~/.claude/revlimiter-statusline.sh` and `~/Library/Application Support/Revlimiter/claude-usage/`.
- `~/Library/Application Support/Revlimiter/snapshots.json`: usage numbers, labels, reset times and timestamps.
- Its own UserDefaults: thresholds, pill position, menu bar visibility, alert state and update check state (`claudeUsageEnabled`, `checkForUpdates`, `updateLastCheck`, `updateLatestVersion`, `updateLatestURL`, `updateDismissedVersion`, `updateNotifiedVersion`).

The official `agy` CLI connects to Google and writes its own files under `~/.gemini`.

It also posts local notifications.

Tokens are never logged, stored or sent anywhere except the provider's own endpoint.

It does not request Accessibility, Screen Recording or Full Disk Access. To report a security issue, see [SECURITY.md](SECURITY.md).

## Update & uninstall

**Update:** Revlimiter checks GitHub Releases once a day by default. When a new version is available, the panel's Download button opens the release page, and Revlimiter sends one macOS notification per new version. You can turn off update checks in Settings.

- **Homebrew** — Run `brew upgrade --cask revlimiter`.
- **DMG** — Download the new `Revlimiter-<version>.dmg`, quit Revlimiter and replace the app in Applications.

If you enabled [Show Claude usage](#claude-code), turn it off in Settings before uninstalling Revlimiter.

**Uninstall with Homebrew** — Run `brew uninstall --cask revlimiter`. To also remove Revlimiter's data and settings, run `brew uninstall --zap --cask revlimiter` instead.

**Uninstall a DMG installation**

If you enabled [Show Claude usage](#claude-code), turn it off in Settings before uninstalling Revlimiter.

1. Quit Revlimiter.
2. Delete `Revlimiter.app` from Applications.
3. Remove its data and settings:

```sh
rm -rf ~/Library/Application\ Support/Revlimiter
defaults delete io.github.stanleyoho.revlimiter
```

## FAQ

**Which AI tools are supported?**
Supported tools are Claude Code (subscription required, enable **Show Claude usage** in Settings), Codex CLI with a ChatGPT account and Antigravity CLI 1.5.22 or later for Gemini. Gemini CLI is unsupported.

**Which language does the interface use?**
Revlimiter uses whichever of English or Traditional Chinese comes first in your macOS preferred languages (zh-Hant, zh-TW and zh-HK count as Traditional Chinese), and English if neither is listed. To change only Revlimiter, open **System Settings → General → Language & Region → Applications**, add Revlimiter, pick a language, then relaunch it. After you switch language, labels from the last saved data may stay in the old language until the next refresh.

**macOS says Revlimiter is "damaged" or "can't be opened".**
That is the quarantine flag on an unnotarized app, not a corrupted download. See [First launch](#first-launch).

**Does it run on Intel Macs?**
Yes. The app is universal (Apple silicon and Intel) and needs macOS 14 or later.

**A provider shows no data.**
Check your Codex CLI sign-in. For Gemini, run `agy` in Terminal, sign in and allow up to five minutes for usage to appear. For Claude Code, see [status line troubleshooting](#claude-code).

**Where can I check Claude Code usage limits?**
Run `/usage` in Claude Code to see its limits. To see them in the menu bar, enable [Show Claude usage](#claude-code). If you enable Insights, it can still show your Claude Code history from local logs.

## Build from source

Requires macOS 14+ and a Swift 6 toolchain (Xcode or Command Line Tools).

```sh
swift test
scripts/bundle.sh
open build/Revlimiter.app
```

To build the release package (`dist/Revlimiter-1.0.0.dmg` and its `.sha256` file):

```sh
scripts/package.sh --version 1.0.0
```

To regenerate the app icon:

```sh
scripts/make-icon.sh
```

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). Never paste tokens, `auth.json` or request headers into an issue; see [SECURITY.md](SECURITY.md).

## Not affiliated

Revlimiter is an independent project. It is not affiliated with, endorsed by, or sponsored by Anthropic, OpenAI, or Google. Claude, Claude Code, ChatGPT, Codex, Gemini and Antigravity are trademarks of their respective owners; their names and logos are used only to identify the services Revlimiter reads.

## License

[MIT](LICENSE)
