<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Revlimiter 圖示">
</p>

<h1 align="center">Revlimiter</h1>

<p align="center">逼近紅線前先知道：把 Claude Code、Codex 與 Gemini 的用量上限放進 macOS 選單列。</p>

<p align="center"><a href="README.md">English</a> | 繁體中文</p>

<p align="center">
  <a href="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml"><img src="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/stanleyoho/revlimiter/releases/latest"><img src="https://img.shields.io/github/v/release/stanleyoho/revlimiter" alt="最新版本"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="授權：MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey" alt="macOS 14+">
</p>

<p align="center">
  <img src="docs/images/panel-zh-TW.png" width="360" alt="Revlimiter 懸浮數字條與展開的詳細面板">
</p>

[安裝](#安裝) · [第一次開啟](#第一次開啟) · [隱私與安全](#隱私與安全) · [從原始碼建置](#從原始碼建置) · [常見問題](#常見問題)

> [!NOTE]
> 發行版本只有 ad-hoc 簽署，**未經 Apple 公證（notarize）**，所以 macOS 第一次開啟時會擋下來。請照[第一次開啟](#第一次開啟)操作，只需做一次。

## 功能

- 一眼看到 Claude Code、Codex 與 Gemini（Antigravity）的用量上限：各項已用多少、何時重置。
- 選單列項目為每個服務顯示一個彩色圓點，後面接著該服務的 5 小時與每週百分比（例如 `6/45`）；點一下開啟詳細面板。
- 懸浮數字條可拖到螢幕任何位置；點一下開啟或關閉同一個面板。
- 用量跨過警告或危險門檻時發出通知（兩個門檻都可調整）。
- 可選的**洞察（Insights）**視窗：顯示 Claude Code、Codex 與 Gemini（Antigravity）的使用歷史與習慣（30 天 token 走勢、連續使用天數、26 週熱度圖、工具成功率、最活躍時段）。預設關閉，開啟後才會讀取本機的 agent 紀錄。
- 可選擇開機時啟動。
- 通用（universal）app，支援 Apple 晶片與 Intel，需要 macOS 14 以上，沒有第三方相依套件。
- 英文與繁體中文介面（跟隨 macOS 的語言設定）。

## 支援的服務

| 服務 | 顯示內容 | 需要什麼 |
|------|----------|----------|
| Claude Code | 5 小時上限與每週上限（全部 model、各別 model）、方案標籤 | 這台 Mac 上已登入 Claude Code。Revlimiter 從 macOS 鑰匙圈讀取 Claude Code 的登入資料（`Claude Code-credentials`）。 |
| Codex | Codex 用量上限、方案標籤 | Codex CLI 已用 ChatGPT 帳號登入（`~/.codex/auth.json`）。若登入已過期，會退而使用 Codex 工作紀錄（`~/.codex/sessions/`）裡最近一次的數字。 |
| Gemini（透過 Antigravity） | Antigravity 回報的 Gemini 用量上限、方案標籤 | Antigravity 正在這台 Mac 上執行。Revlimiter 會找到它的本機 language server，並透過 `127.0.0.1` 詢問。 |

尚未設定的工具在沒有用量資料時會顯示「這台 Mac 尚未設定」。如果 Antigravity 沒有執行，卡片會顯示「開啟 Antigravity 才能讀取」。

## 安裝

**Homebrew**

Homebrew 要求先信任第三方 tap。信任指令只需執行一次，接著即可安裝 Revlimiter。

```sh
brew trust stanleyoho/tap
brew install --cask stanleyoho/tap/revlimiter
```

安裝後仍需完成[第一次開啟](#第一次開啟)的一次性步驟。

**DMG**

1. 前往[最新 Release](https://github.com/stanleyoho/revlimiter/releases/latest)，下載 `Revlimiter-<版本>.dmg`，例如 `Revlimiter-1.0.0.dmg`（macOS 14 以上，Apple 晶片或 Intel 皆可）。
2. 開啟 dmg，把 Revlimiter 拖進**應用程式**。
3. 完成[第一次開啟](#第一次開啟)的一次性步驟。

要驗證下載檔，請把同一個 Release 的 `.sha256` 檔放在 dmg 旁邊，然後執行：

```sh
cd ~/Downloads
shasum -a 256 -c Revlimiter-1.0.0.dmg.sha256
```

檔案完整時會印出 `Revlimiter-1.0.0.dmg: OK`。請把 `1.0.0` 換成你下載的版本。

標記為 `-rc` 的 Release（例如 `v1.0.0-rc.1`）是預先發行的測試版。一般使用者請下載最新的正式 Release。

## 第一次開啟

Revlimiter 目前**未經公證**，所以 macOS 第一次會顯示警告。這是未簽署 app 的正常現象，不代表下載檔有問題。

**macOS 15 以上**

1. 從應用程式開啟 Revlimiter。macOS 警告無法驗證 app 時，按**完成**（或**取消**），不要按**移到垃圾桶**。
2. 開啟**系統設定 → 隱私權與安全性**，捲到**安全性**，按 Revlimiter 旁的**強制打開**（Open Anyway）。
3. 輸入密碼或使用 Touch ID 確認，再按**打開**。

被擋下後，強制打開按鈕大約會出現一小時。若按鈕消失，再開一次 app 即可。

**macOS 14**

在應用程式中按住 Control 點 Revlimiter，選**打開**，再按一次**打開**。

**若以上都不行**（例如出現「Revlimiter 已損毀，無法打開」），請在終端機清除隔離（quarantine）標記：

```sh
xattr -dr com.apple.quarantine /Applications/Revlimiter.app
```

只對從本專案 Releases 頁面下載的 app 執行。這會關閉 macOS 對該 app 的一項安全檢查。

**接著，第一次執行時：**

- **鑰匙圈提示。** macOS 會問一次是否允許 Revlimiter 使用 `Claude Code-credentials` 項目。那是 Claude Code 的登入資料；Revlimiter 需要它才能向 Anthropic 查詢你的用量。選**永遠允許**以後就不再詢問，選**允許**則每次都會問。
- **通知。** macOS 會問是否允許 Revlimiter 發送通知。若想收到門檻警示，請允許。

## 使用方式

Revlimiter 沒有 Dock 圖示，出現在兩個地方：

- **選單列項目。** 每個服務顯示一個彩色圓點，後面接著該服務最高的 5 小時百分比與最高的每週百分比（例如 `6/45`）；只有其中一種時就只顯示那一個。數字跨過警告或危險門檻時會變色。點一下開啟詳細面板，查看各項上限與重置時間。
- **懸浮數字條。** 一條小小的列，顯示各服務的圖示與最高用量。拖曳可移動位置；點一下開啟或關閉面板。可以在設定中關閉。

面板中的齒輪會開啟**設定**：

- 警告與危險門檻（用量跨過時發出通知）。
- **開啟洞察：**洞察視窗的開關（預設關閉）。
- 開機時啟動。
- 顯示或隱藏懸浮數字條，並可把位置重設回右上角。
- **選單列：** **在選單列顯示用量**，以及每個服務各一個開關。關掉的服務也會從懸浮數字條隱藏，但面板中的卡片與通知仍會保留。關閉顯示用量，或關掉所有服務時，選單列會顯示 RL 圖示。

面板中的圖表按鈕會開啟**洞察（Insights）**，這是獨立的視窗，上方可切換 Claude Code、Codex 與 Gemini（Antigravity），下方有四個分頁：**用量**、**日曆**、**洞察**與**趣味統計**。在你按下視窗裡的**啟用**，或在設定中開啟**開啟洞察**之前，這項功能都是關閉的。視窗開啟時會掃描一次紀錄，之後每 5 分鐘更新一次。Gemini 只記錄你何時、在哪個資料夾用過，所以 token 與工具相關數字會顯示「未提供」。在設定中關掉開關後，視窗會回到啟用前的說明畫面。

請先登入各個工具（Claude Code、Codex CLI、Antigravity）；Revlimiter 只讀取這些工具本來就存放的資料。

## 隱私與安全

Revlimiter 沒有伺服器、沒有帳號、沒有遙測。原始碼公開，可供檢視。

**網路。** 只連線到這些主機：

- `api.anthropic.com`（`/api/oauth/usage`），取得 Claude Code 用量。
- `chatgpt.com`（`/backend-api/wham/usage`），取得 Codex 用量。
- `127.0.0.1`，也就是 Antigravity 的本機 language server，取得 Gemini 用量。
- `api.github.com`（`/repos/stanleyoho/revlimiter/releases/latest`），每天檢查一次更新，可在設定中關閉。

**讀取的內容：**

- `Claude Code-credentials` 鑰匙圈項目，透過 `/usr/bin/security` 讀取。macOS 可能會詢問一次。
- `~/.codex/auth.json`。
- `~/.codex/sessions/` 工作紀錄（僅作備援）。
- 僅在開啟洞察時：`~/.claude/projects/`（Claude Code 工作紀錄）、`~/.codex/sessions/`（Codex 工作紀錄）與 `~/.gemini/antigravity-cli/`（Antigravity 歷史）。只會從中讀取時間戳記、token 數量、模型名稱、工具名稱與結果、專案資料夾、app 版本與壓縮標記；對話內容不會被保留或記錄。所有計算都在這台 Mac 上完成，只存在記憶體中，不會上傳，也不會寫入磁碟。
- 目前使用者的行程清單，用來找到 Antigravity 伺服器。
- Antigravity language server 行程的環境變數（只讀這一個行程），用來在 Antigravity 以 hub 模式執行時取得它的本機 CSRF 權杖。

**寫入的內容：**

- `~/Library/Application Support/Revlimiter/snapshots.json`：用量數字、標籤、重置時間與時間戳記。
- 自己的 UserDefaults：門檻、數字條位置、選單列顯示設定、警示狀態及更新檢查狀態（`checkForUpdates`、`updateLastCheck`、`updateLatestVersion`、`updateLatestURL`、`updateDismissedVersion`、`updateNotifiedVersion`）。

另外會發送本機通知。

權杖（token）不會被記錄、儲存，也不會傳送到各服務自己的端點以外的任何地方。

它不會要求輔助使用、螢幕錄製或完整磁碟取用權限。若要回報安全問題，請見 [SECURITY.md](SECURITY.md)。

## 更新與解除安裝

**更新** — Revlimiter 預設每天向 GitHub Releases 檢查一次更新。發現新版時，面板會顯示可開啟 Release 頁面的下載按鈕，且每個新版只會發送一次 macOS 通知。你可以在設定中關閉更新檢查。

- **Homebrew** — 執行 `brew upgrade --cask revlimiter`。
- **DMG** — 下載新的 `Revlimiter-<版本>.dmg`，結束 Revlimiter，再替換「應用程式」中的 app。

**用 Homebrew 解除安裝** — 執行 `brew uninstall --cask revlimiter`。若也要移除 Revlimiter 的資料與設定，請改用 `brew uninstall --zap --cask revlimiter`。

**解除安裝透過 DMG 安裝的 app**

1. 結束 Revlimiter。
2. 從應用程式刪除 `Revlimiter.app`。
3. 移除它的資料與設定：

```sh
rm -rf ~/Library/Application\ Support/Revlimiter
defaults delete io.github.stanleyoho.revlimiter
```

請不要刪除 `Claude Code-credentials` 鑰匙圈項目。它屬於 Claude Code，不是 Revlimiter 的。

## 常見問題

**支援哪些 AI 工具？**
支援 Claude Code、Codex（CLI，以 ChatGPT 帳號登入），以及只能透過 Antigravity 使用的 Gemini。不支援 Gemini CLI 與其他工具。每個工具都必須已在這台 Mac 上登入或正在執行。

**介面語言是怎麼決定的？**
Revlimiter 會依 macOS 偏好語言清單的順序，採用最先出現的英文或繁體中文（zh-Hant、zh-TW、zh-HK 都算繁體中文）；兩者都不在清單上時用英文。若只想改 Revlimiter，請到**系統設定 → 一般 → 語言與地區 → App**，加入 Revlimiter 並選擇語言，然後重新開啟 app。切換語言後，上次儲存的資料中的標籤可能會維持舊語言，直到下一次更新。

**macOS 說 Revlimiter「已損毀」或「無法打開」。**
那是未公證 app 身上的隔離標記，不是下載檔損毀。請見[第一次開啟](#第一次開啟)。

**Intel Mac 能用嗎？**
可以。app 是 universal（Apple 晶片與 Intel），需要 macOS 14 以上。

**某個服務沒有資料。**
確認你已登入該工具（Claude Code、Codex CLI），或 Antigravity 正在執行。若 Claude Code 或 Codex 顯示登入過期，請先開一下該工具讓它更新權杖。

**為什麼 macOS 會問鑰匙圈？**
為了讀取 Claude Code 自己的登入資料，Revlimiter 才能向 Anthropic 查詢你的用量。見[隱私與安全](#隱私與安全)。

## 從原始碼建置

需要 macOS 14 以上與 Swift 6 工具鏈（Xcode 或 Command Line Tools）。

```sh
swift test
scripts/bundle.sh
open build/Revlimiter.app
```

要建置發行封裝（`dist/Revlimiter-1.0.0.dmg` 與其 `.sha256` 檔）：

```sh
scripts/package.sh --version 1.0.0
```

要重新產生 app 圖示：

```sh
scripts/make-icon.sh
```

## 參與貢獻

歡迎提出 issue 與 pull request，請見 [CONTRIBUTING.md](CONTRIBUTING.md)。請勿把權杖、`auth.json` 或請求標頭貼到 issue；見 [SECURITY.md](SECURITY.md)。

## 非官方聲明

Revlimiter is an independent project. It is not affiliated with, endorsed by, or sponsored by Anthropic, OpenAI, or Google. Claude, Claude Code, ChatGPT, Codex, Gemini and Antigravity are trademarks of their respective owners; their names and logos are used only to identify the services Revlimiter reads.

（中文說明：Revlimiter 是獨立專案，與 Anthropic、OpenAI、Google 沒有隸屬、背書或贊助關係。上述名稱與標誌為各自擁有者的商標，僅用來標示 Revlimiter 所讀取的服務。）

## 授權

[MIT](LICENSE)
