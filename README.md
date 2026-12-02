<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Revlimiter icon">
</p>

<h1 align="center">Revlimiter</h1>

<p align="center">Know when you're near the redline: Claude Code, Codex and Gemini usage limits in your macOS menu bar.</p>

<p align="center">English | <a href="README.zh-TW.md">繁體中文</a></p>

<p align="center">
  <a href="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml"><img src="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/stanleyoho/revlimiter/releases/latest"><img src="https://img.shields.io/github/v/release/stanleyoho/revlimiter" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey" alt="macOS 14+">
</p>

<p align="center">
  <img src="docs/images/panel-en.png" width="360" alt="Revlimiter floating pill with its detail panel open">
</p>

[Install](#install) · [First launch](#first-launch) · [Privacy](#privacy--security) · [Build](#build-from-source) · [FAQ](#faq)

> [!NOTE]
> Release builds are ad-hoc signed and **not notarized** by Apple, so macOS blocks the first launch. Follow [First launch](#first-launch); you only do it once.

## Features

- Shows your Claude Code, Codex and Gemini (Antigravity) usage limits at a glance, with how much of each limit is used and when it resets.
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
| Claude Code | 5-hour limit and weekly limits (all models, per-model), plan badge | Claude Code signed in on this Mac. Revlimiter reads Claude Code's login from the macOS keychain (`Claude Code-credentials`). |
| Codex | Codex rate limits, plan badge | Codex CLI signed in with a ChatGPT account (`~/.codex/auth.json`). If the sign-in has expired, it falls back to the last numbers in the Codex session logs (`~/.codex/sessions/`). |
| Gemini (via Antigravity) | Gemini limits reported by Antigravity, plan badge | Antigravity running on this Mac. Revlimiter finds its local language server and asks it on `127.0.0.1`. |

A tool that is not set up shows “Not set up on this Mac” when no usage data is available. If Antigravity is not running, its card shows “Open Antigravity to read usage”.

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

- **Keychain prompt.** macOS asks once whether Revlimiter may use the `Claude Code-credentials` item. That item is Claude Code's login; Revlimiter needs it to ask Anthropic for your usage. Choose **Always Allow** to avoid being asked again, or **Allow** to be asked each time.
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
- **Menu bar:** **Show usage in menu bar**, plus one switch per service. A service you turn off is also hidden from the floating pill; its panel card and notifications stay. With usage off, or every service off, the menu bar shows the RL icon.

The panel's chart button opens **Insights**, a separate window with a switcher for Claude Code, Codex and Gemini (Antigravity) and four tabs: **Usage**, **Calendar**, **Insights** and **Fun stats**. It is off until you press **Enable** in the window or turn on **Turn on Insights** in Settings. It scans the logs when it opens and every 5 minutes while it stays open. Gemini only records when and where you used it, so token and tool numbers show "Not provided". Turning the switch off in Settings returns the window to the opt-in screen.

Sign in to each tool first (Claude Code, Codex CLI, Antigravity); Revlimiter only reads what those tools already store.

## Privacy & security

Revlimiter has no server, no account and no telemetry. The source is open to audit.

**Network.** It contacts only these hosts:

- `api.anthropic.com` (`/api/oauth/usage`) for Claude Code usage.
- `chatgpt.com` (`/backend-api/wham/usage`) for Codex usage.
- `127.0.0.1`, Antigravity's local language server, for Gemini usage.
- `api.github.com` (`/repos/stanleyoho/revlimiter/releases/latest`) once a day for update checks. You can turn this off in Settings.

**What it reads:**

- The `Claude Code-credentials` keychain item, through `/usr/bin/security`. macOS may ask once.
- `~/.codex/auth.json`.
- `~/.codex/sessions/` logs (fallback only).
- Only when Insights is turned on: `~/.claude/projects/` (Claude Code session logs), `~/.codex/sessions/` (Codex session logs) and `~/.gemini/antigravity-cli/` (Antigravity history). From these it reads only timestamps, token counts, model names, tool names and results, project folders, app versions and compaction markers. Conversation text is never kept or logged. Everything is computed on this Mac, held in memory and never uploaded or written to disk.
- The current user's process list, to find the Antigravity server.
- The environment of the Antigravity language server process (only that one process), to get its local CSRF token when Antigravity runs in hub mode.

**What it writes:**

- `~/Library/Application Support/Revlimiter/snapshots.json`: usage numbers, labels, reset times and timestamps.
- Its own UserDefaults: thresholds, pill position, menu bar visibility, alert state and update check state (`checkForUpdates`, `updateLastCheck`, `updateLatestVersion`, `updateLatestURL`, `updateDismissedVersion`, `updateNotifiedVersion`).

It also posts local notifications.

Tokens are never logged, stored or sent anywhere except the provider's own endpoint.

It does not request Accessibility, Screen Recording or Full Disk Access. To report a security issue, see [SECURITY.md](SECURITY.md).

## Update & uninstall

**Update:** Revlimiter checks GitHub Releases once a day by default. When a new version is available, the panel's Download button opens the release page, and Revlimiter sends one macOS notification per new version. You can turn off update checks in Settings.

- **Homebrew** — Run `brew upgrade --cask revlimiter`.
- **DMG** — Download the new `Revlimiter-<version>.dmg`, quit Revlimiter and replace the app in Applications.

**Uninstall with Homebrew** — Run `brew uninstall --cask revlimiter`. To also remove Revlimiter's data and settings, run `brew uninstall --zap --cask revlimiter` instead.

**Uninstall a DMG installation**

1. Quit Revlimiter.
2. Delete `Revlimiter.app` from Applications.
3. Remove its data and settings:

```sh
rm -rf ~/Library/Application\ Support/Revlimiter
defaults delete io.github.stanleyoho.revlimiter
```

Do not delete the `Claude Code-credentials` keychain item. It belongs to Claude Code, not Revlimiter.

## FAQ

**Which AI tools are supported?**
Claude Code, Codex (the CLI, signed in with a ChatGPT account), and Gemini only through Antigravity. Gemini CLI and other tools are not supported. Each tool must already be signed in or running on this Mac.

**Which language does the interface use?**
Revlimiter uses whichever of English or Traditional Chinese comes first in your macOS preferred languages (zh-Hant, zh-TW and zh-HK count as Traditional Chinese), and English if neither is listed. To change only Revlimiter, open **System Settings → General → Language & Region → Applications**, add Revlimiter, pick a language, then relaunch it. After you switch language, labels from the last saved data may stay in the old language until the next refresh.

**macOS says Revlimiter is "damaged" or "can't be opened".**
That is the quarantine flag on an unnotarized app, not a corrupted download. See [First launch](#first-launch).

**Does it run on Intel Macs?**
Yes. The app is universal (Apple silicon and Intel) and needs macOS 14 or later.

**A provider shows no data.**
Check that you are signed in to that tool (Claude Code, Codex CLI) or that Antigravity is running. If Claude Code or Codex says the login expired, open that tool once so it refreshes its token.

**Why does macOS ask about the keychain?**
To read Claude Code's own login so Revlimiter can ask Anthropic for your usage. See [Privacy & security](#privacy--security).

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
