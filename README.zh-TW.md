<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Revlimiter 圖示">
</p>

<h1 align="center">Revlimiter</h1>

<p align="center">逼近紅線前先知道：把 Claude Code、Codex 與透過 Antigravity 取得的 Gemini 用量上限放進 macOS 選單列。</p>

<p align="center"><a href="README.md">English</a> | 繁體中文</p>

<p align="center">
  <a href="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml"><img src="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/stanleyoho/revlimiter/releases/latest"><img src="https://img.shields.io/github/v/release/stanleyoho/revlimiter" alt="最新版本"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="授權：MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey" alt="macOS 14+">
</p>

[安裝](#安裝) · [第一次開啟](#第一次開啟) · [隱私與安全](#隱私與安全) · [從原始碼建置](#從原始碼建置) · [常見問題](#常見問題)

> [!NOTE]
> 發行版本只有 ad-hoc 簽署，**未經 Apple 公證（notarize）**，所以 macOS 第一次開啟時會擋下來。請照[第一次開啟](#第一次開啟)操作，只需做一次。

## 功能

- 一眼看到 Claude Code（選用）、Codex 與 Gemini（Antigravity）的用量上限：各項已用多少、何時重置。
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
| Claude Code | 5 小時與每週用量、重置時間 | 訂閱方案，並開啟「顯示 Claude 用量」 |
| Codex | Codex 用量上限、方案標籤 | Codex CLI 已用 ChatGPT 帳號登入（`~/.codex/auth.json`）。若登入已過期，會退而使用 Codex 工作紀錄（`~/.codex/sessions/`）裡最近一次的數字。 |
| Gemini（透過 Antigravity） | 5 小時與每週用量、重置時間 | 已登入的 Antigravity CLI（agy）1.5.22 以上 |

Codex 尚未設定時會顯示「這台 Mac 尚未設定」。Gemini 卡片會提示你安裝、登入或更新 agy。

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
- **選單列：** 關掉**顯示選單列圖示**後，點懸浮數字條開啟面板。若也關掉懸浮數字條，圖示會自動出現。**在選單列顯示用量**，以及每個服務各一個開關。關掉的服務也會從懸浮數字條隱藏，但面板中的卡片與通知仍會保留。選單列圖示顯示時，若關閉顯示用量或關掉所有服務，選單列會顯示 RL 圖示。

面板中的圖表按鈕會開啟**洞察（Insights）**，這是獨立的視窗，上方可切換 Claude Code、Codex 與 Gemini（Antigravity），下方有四個分頁：**用量**、**日曆**、**洞察**與**趣味統計**。在你按下視窗裡的**啟用**，或在設定中開啟**開啟洞察**之前，這項功能都是關閉的。視窗開啟時會掃描一次紀錄，之後每 5 分鐘更新一次。Gemini 只記錄你何時、在哪個資料夾用過，所以 token 與工具相關數字會顯示「未提供」。在設定中關掉開關後，視窗會回到啟用前的說明畫面。

請登入 Codex CLI。要查看 Gemini，請用官方腳本 `curl -fsSL https://antigravity.google/cli/install.sh | bash` 或 `brew install --cask antigravity-cli` 安裝，再執行 `agy` 登入。Revlimiter 每 5 分鐘執行一次 `agy usage --json`，不用開啟 Antigravity App。

### Claude Code

在設定打開「顯示 Claude 用量」，再用一次 Claude Code。Revlimiter 每 30 秒檢查本機檔案，只有使用 Claude Code 時才會更新用量。狀態列沒有提供 Fable 每週額度或方案名稱。同一期取最高用量，所以中途調降的數字可能要等到重置才會反映。

**一直沒出現？** 請確認帳號有訂閱、已信任專案資料夾，再檢查是否啟用 `disableAllHooks`、專案另設 `statusLine`，或自訂了 `CLAUDE_CONFIG_DIR`。自動安裝使用預設的個人設定目錄。

Revlimiter 讀取並修改 `~/.claude/settings.json`，在同一目錄備份為 `settings.json.before-revlimiter`（同名時加時間戳），把還原資料存入 `revlimiter-restore.json`，並安裝 `revlimiter-statusline.sh`。腳本查詢對話紀錄檔的修改時間，把輸入轉交原指令，並以工作階段 ID 為檔名，在 `~/Library/Application Support/Revlimiter/claude-usage/` 儲存格式版本、取樣時間和 `rate_limits`。Revlimiter 讀取這些檔案並更新 `active`。Claude 用量功能不讀取登入權杖，也不向 Anthropic 發出請求。

解除安裝前請先關閉開關。手動清理時，比對備份與現有設定，只還原原本的 `statusLine`（原本沒有就移除）。確認沒有指令引用腳本後，刪除腳本、還原檔與用量資料夾。備份可在不再需要時刪除。標記超過 24 小時沒更新，腳本就會停止記錄。

## 隱私與安全

Revlimiter 沒有伺服器、沒有帳號、沒有遙測。原始碼公開，可供檢視。

**網路。** Revlimiter 直接連線的主機如下。

- `chatgpt.com`（`/backend-api/wham/usage`），取得 Codex 用量。
- `api.github.com`（`/repos/stanleyoho/revlimiter/releases/latest`），每天檢查一次更新，可在設定中關閉。

**讀取的內容：**

- `~/.codex/auth.json`。
- `~/.codex/sessions/` 工作紀錄（僅作備援）。
- 開啟「顯示 Claude 用量」時：`~/.claude/settings.json` 與 `~/Library/Application Support/Revlimiter/claude-usage/`。狀態列腳本只查詢對話紀錄檔的修改時間，不讀取內容。
- 僅在開啟洞察時：`~/.claude/projects/`（Claude Code 工作紀錄）、`~/.codex/sessions/`（Codex 工作紀錄）與 `~/.gemini/antigravity-cli/`（Antigravity 歷史）。只會從中讀取時間戳記、token 數量、模型名稱、工具名稱與結果、專案資料夾、app 版本與壓縮標記；對話內容不會被保留或記錄。所有計算都在這台 Mac 上完成，只存在記憶體中，不會上傳，也不會寫入磁碟。
- Gemini 用量來自官方 `agy` 的標準輸出。Revlimiter 不讀取它的登入檔。

**寫入的內容：**

- 開啟「顯示 Claude 用量」時：`~/.claude/settings.json`、`~/.claude/settings.json.before-revlimiter*`、`~/.claude/revlimiter-restore.json`、`~/.claude/revlimiter-statusline.sh` 和 `~/Library/Application Support/Revlimiter/claude-usage/`。
- `~/Library/Application Support/Revlimiter/snapshots.json`：用量數字、標籤、重置時間與時間戳記。
- 自己的 UserDefaults：門檻、數字條位置、選單列顯示設定、警示狀態及更新檢查狀態（`claudeUsageEnabled`、`checkForUpdates`、`updateLastCheck`、`updateLatestVersion`、`updateLatestURL`、`updateDismissedVersion`、`updateNotifiedVersion`）。

官方 `agy` 自行連線到 Google，並在 `~/.gemini` 寫入自己的檔案。

另外會發送本機通知。

權杖（token）不會被記錄、儲存，也不會傳送到各服務自己的端點以外的任何地方。

它不會要求輔助使用、螢幕錄製或完整磁碟取用權限。若要回報安全問題，請見 [SECURITY.md](SECURITY.md)。

## 更新與解除安裝

**更新** — Revlimiter 預設每天向 GitHub Releases 檢查一次更新。發現新版時，面板會顯示可開啟 Release 頁面的下載按鈕，且每個新版只會發送一次 macOS 通知。你可以在設定中關閉更新檢查。

- **Homebrew** — 執行 `brew upgrade --cask revlimiter`。
- **DMG** — 下載新的 `Revlimiter-<版本>.dmg`，結束 Revlimiter，再替換「應用程式」中的 app。

如果開過[顯示 Claude 用量](#claude-code)，請先在設定關掉它，再解除安裝。

**用 Homebrew 解除安裝** — 執行 `brew uninstall --cask revlimiter`。若也要移除 Revlimiter 的資料與設定，請改用 `brew uninstall --zap --cask revlimiter`。

**解除安裝透過 DMG 安裝的 app**

如果開過[顯示 Claude 用量](#claude-code)，請先在設定關掉它，再解除安裝。

1. 結束 Revlimiter。
2. 從應用程式刪除 `Revlimiter.app`。
3. 移除它的資料與設定：

```sh
rm -rf ~/Library/Application\ Support/Revlimiter
defaults delete io.github.stanleyoho.revlimiter
```

## 常見問題

**支援哪些 AI 工具？**
支援 Claude Code（需訂閱方案，並在設定開啟「顯示 Claude 用量」）、Codex CLI（以 ChatGPT 帳號登入）與 Gemini（透過 Antigravity CLI 1.5.22 以上）。不支援 Gemini CLI。

**介面語言是怎麼決定的？**
Revlimiter 會依 macOS 偏好語言清單的順序，採用最先出現的英文或繁體中文（zh-Hant、zh-TW、zh-HK 都算繁體中文）；兩者都不在清單上時用英文。若只想改 Revlimiter，請到**系統設定 → 一般 → 語言與地區 → App**，加入 Revlimiter 並選擇語言，然後重新開啟 app。切換語言後，上次儲存的資料中的標籤可能會維持舊語言，直到下一次更新。

**macOS 說 Revlimiter「已損毀」或「無法打開」。**
那是未公證 app 身上的隔離標記，不是下載檔損毀。請見[第一次開啟](#第一次開啟)。

**Intel Mac 能用嗎？**
可以。app 是 universal（Apple 晶片與 Intel），需要 macOS 14 以上。

**某個服務沒有資料。**
請確認已登入 Codex CLI。Gemini 請在終端機執行 `agy` 登入，最多等 5 分鐘再查看。Claude Code 請參考[狀態列排查說明](#claude-code)。

**在哪裡可以查看 Claude Code 用量上限？**
請在 Claude Code 裡執行 `/usage` 查看用量上限。想在選單列查看，請開啟[顯示 Claude 用量](#claude-code)。開啟洞察後，仍可從本機紀錄查看 Claude Code 的使用歷史。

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
