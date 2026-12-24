# Gemini 用量改用官方 CLI＋選單列圖示開關：開發規劃

- 日期：2026-12-24 ｜ 專案：`/Users/stanley/stanley-project/ai-usage-menubar`（Revlimiter，基準 main `fb268fb`） ｜ 任務檔：`/Users/stanley/stanley-project/tasks/2026-12-24-rl-gemini-agy-usage.md`
- 狀態：已確認（2026-12-24，Stanley：「都照推薦，開工」，D1–D4 照推薦）

**結論**：兩件事可以做，拆成兩支依序跑。(1) Gemini 用量改由官方指令 `agy usage --json` 取得，不用再開 Antigravity。(2) 設定新增「顯示選單列圖示」，關掉後整個圖示消失，改用懸浮數字條開面板。第 1 節 4 題都照推薦。

## 1. 要你決定的事

| # | 問題 | 推薦 | 理由與證據 | 其他選項與代價 |
|---|---|---|---|---|
| D1 | 舊的抓法（找 Antigravity 行程、呼叫它的內部介面）要留著當備援嗎 | 移除 | 內部介面沒有公開合約；Antigravity 條款列為允許的是「headless 使用 CLI」，沒列這個介面（`docs/research/2026-12-24-gemini-headless.md`「條款原文」）。兩條路並存還可能混到兩個帳號的數字 | 留備援：只裝 IDE、沒裝 CLI 的人照舊可用，但要維護兩套並處理帳號不一致 |
| D2 | Gemini 多久抓一次 | 每 5 分鐘；額度重置時間一到也會抓一次 | 實測一次約 2–5 秒、CPU 0.5–0.9 秒、記憶體峰值約 230–260 MB。照現在每 30 秒抓一次等於一天 2,880 次，每 5 分鐘是 288 次。代價：Gemini 超過門檻的通知最多晚約 5 分鐘 | 每 2 分鐘：較即時，一天 720 次。每 10 分鐘：更省，數字最多舊 10 分鐘 |
| D3 | 「要不要顯示在選單列」指什麼 | 新增「顯示選單列圖示」，關掉後整個圖示消失 | 現在已有「在選單列顯示用量」（`SettingsView.swift:42`），你目前是關的（`showUsageInMenuBar = 0`），但關掉後仍留一個 RL 圖示，沒有選項能拿掉它 | (b) 每個服務分開控制選單列與懸浮數字條：現在關一個服務，兩邊會一起消失。(c) 現有選項就夠，不做 |
| D4 | 做完後，你這台 Mac 正在用的舊版要不要換成新版 | 先不換；另開一支讓 collab 改從 Claude Code 官方 statusline 讀 Claude 額度，完成後再換。**會少一項**：statusline 只有 5 小時與每週總量，沒有 Fable 週額度，collab 會把 Fable 標成「未知」 | 你現在跑的是 11-26 編譯的舊版，還會抓 Claude 用量；`collab snapshot` 的 Claude 額度就是讀它寫的檔（`collab/quota.py` 的 `read_claude`）。新版已依 12-03 決定移除 Claude 用量，換了 collab 就讀不到。statusline 的欄位與限制見 `docs/research/2026-12-03-claude-terms.md`「b. 官方 statusline JSON」；開 Claude Code 並有第一次回應後才會更新 | 直接換：馬上有新面板與兩個新功能，但 collab 派工前看不到 Claude 額度，你也看不到 Claude 用量。一直留舊版：Fable 額度照看，但你用不到這次的功能。新舊同時開不可行：兩者寫同一個 `snapshots.json`，會互相蓋掉 |

## 2. 需求

- **要解決的問題**
  - Gemini 用量停在 2026-12-21 10:59（本機 `snapshots.json` 的 `fetchedAt`），因為 Antigravity 沒開就讀不到（`AntigravityProvider.swift:35-37`）。
  - 舊抓法沒有週期長度，只能用「6 小時內重置就算 5 小時」猜（`AntigravityParsers.swift` 的 `parse`），所以每週額度看不到、時間刻度也畫不出來。
  - 選單列圖示無法完全隱藏。
- **做完的樣子**
  - 裝了 `agy` 並登入的人，不開 Antigravity 也看得到 Gemini 的 5 小時與每週兩個額度，各有倒數與時間刻度。
  - 沒裝、沒登入、版本太舊，卡片各顯示一句該怎麼做。
  - 設定裡關掉「顯示選單列圖示」後，圖示消失，懸浮數字條照常可用。
- **不做**：Antigravity 裡 Claude／GPT 模型的額度；代替使用者安裝、登入或更新 `agy`；讀任何 Google 憑證；恢復 Revlimiter 的 Claude 用量；讓使用者自訂 `agy` 路徑或更新頻率。

## 3. 架構

| | 現在 | 改動後 |
|---|---|---|
| 來源 | `ps` 找行程 → 取 CSRF token → `lsof` 找埠 → 本機 HTTPS | 執行 `agy usage --json`，讀 stdout |
| Gemini 額度 | 每個 model 一列，週期用猜的 | 5 小時、每週各一列，週期由 CLI 標明 |
| 需要 | Antigravity App 開著 | `agy` 1.5.22 以上，已登入 |

```mermaid
flowchart LR
  P[ProviderPoller<br/>Gemini 每 5 分鐘] --> A[AntigravityProvider]
  A --> F[找 agy 執行檔]
  A --> R[CommandRunner<br/>逾時 20 秒]
  R --> C[agy usage --json]
  C --> G[(Google 後端)]
  C -->|stdout JSON| J[AgyUsageParser]
  J --> S[(UsageStore<br/>snapshots.json)]
  S --> V[面板／選單列／懸浮數字條／通知]
```

- 登入資料全程由 `agy` 自己處理，Revlimiter 不碰。
- 刪除：`AntigravityProcess`、舊的 `AntigravityParser`、`LocalhostTrustingHTTPClient`、`LocalhostTrustDelegate` 與它們的測試，以及合併相同列的 `mergeIdentical`／`MergedLimit`（新資料每個週期只有一列；Codex 走同一個 `panelGeneralRows`，要一起改成直接列出）。
- `ProviderID.antigravity` 的代號不變，使用者既有的顯示設定不會失效。

## 4. 流程圖

### 讀取 Gemini 用量

```mermaid
flowchart TD
  S[輪到 Gemini] --> F{找得到 agy?}
  F -- 否 --> E1[請安裝 Antigravity CLI]
  F -- 是 --> V{agy --version 至少 1.5.22?}
  V -- 否 --> E2[請更新 Antigravity CLI]
  V -- 是 --> U[agy usage --json]
  U --> X{結果}
  X -- 逾時或啟動失敗 --> E3[暫時讀不到，稍後重試]
  X -- 結束碼非 0，訊息含 sign in --> E4[請在終端機執行 agy 登入]
  X -- 其他非 0 --> E3
  X -- 結束碼 0 --> P{JSON 看得懂?}
  P -- 否 --> E5[資料格式改變，請更新 Revlimiter]
  P -- 是，沒有 Gemini 額度 --> N[目前沒有額度資料]
  P -- 是 --> OK[更新兩個額度]
  E1 & E2 & E4 --> W[5 分鐘後再看]
  E3 & E5 --> B[1 分鐘後重試，之後逐次拉長到 10 分鐘<br/>保留上次數字，超過 11 分鐘標示過時]
```

### 選單列圖示

```mermaid
flowchart TD
  A[顯示選單列圖示] -->|開| I[顯示圖示]
  A -->|關| B{懸浮數字條開著?}
  B -- 是 --> H[圖示消失，從懸浮數字條開面板]
  B -- 否 --> I2[圖示仍顯示，避免沒有入口]
  H --> R[使用者關掉懸浮數字條] --> I2
```

## 5. 規格細節

### 5.1 執行 `agy`

- 依序找：`~/.local/bin/agy`（官方安裝腳本的預設位置）、`/opt/homebrew/bin/agy`、`/usr/local/bin/agy`。只用絕對路徑，因為 App 從 Finder 啟動時不讀 shell 設定。
- 參數：`--log-file /dev/null usage --json`。工作目錄 `/`，stdin 關閉，環境變數加 `AGY_CLI_DISABLE_AUTO_UPDATE=true`。
- 每次先跑 `agy --version`（實測 0.07 秒）。低於 1.5.22 不執行 `usage`，因為舊版會怎麼處理這個子指令未驗證。
- 20 秒逾時涵蓋執行與讀完輸出，stdout 與 stderr 同時讀。逾時先送 SIGTERM，2 秒後還在就 SIGKILL。
- `CommandRunner` 要新增：環境變數、工作目錄、逾時，以及非 0 時帶回 stderr（現在 stderr 直接丟掉，`IO.swift` 的 `run`）。stderr 只用來判斷狀態，不顯示、不寫檔。

2026-12-24 在本機 `agy` 1.6.4 實測（Antigravity 沒開）：

| 項目 | 結果 |
|---|---|
| 接近 GUI App 的環境（只有 `HOME`、`PATH`），工作目錄 `/` | 結束碼 0 |
| 沒登入（全新家目錄） | 結束碼 1，stdout 空，stderr `Error: Please sign in to view account usage. …` |
| 自動更新 | log 寫 `Auto-update disabled via environment variable` |
| 日誌檔 | 預設每次多 1 個約 15 KB；指定 `--log-file` 的 2 次沒有新增 |
| 對話檔 | 沒有新增 |
| 結束後的殘留行程 | 0 |
| 輸出含 email | 無 |

### 5.2 解析

只取 `command.data.groups[].buckets[]` 裡 `id` 開頭為 `gemini-` 的項目。

| 輸入 | 結果 |
|---|---|
| `window: "5h"` | 「5 小時」，週期 18,000 秒 |
| `window: "weekly"` | 「每週」，週期 604,800 秒 |
| 其他 `window` | 略過；若因此一列都不剩，視為格式改變 |
| `remaining_fraction: 0.276` | 已用 72.4%，夾在 0–100 |
| 沒有 `remaining_fraction`，有 `reset_time` 且沒有 `remaining_amount` | 視為用完（100%）。用完時欄位會不會省略**未驗證**，沿用舊解析器的規則 |
| 只有 `remaining_amount` | 略過，沒有總量算不出百分比 |
| 沒有 `reset_time` | 照顯示，不畫倒數與刻度 |
| `reset_time` 解析不了，或三個欄位都沒有 | 視為格式改變 |
| `status` 不是 `SUCCESS` | 視為暫時讀不到 |
| `groups` 為空或沒有 Gemini | 「目前沒有額度資料」 |

輸出沒有方案名稱，所以 Gemini 卡片不再有 PRO 徽章。

### 5.3 頻率與過時判斷

- Gemini 基本間隔 300 秒，Codex 維持 30 秒。
- 「資料過時」門檻：Codex 維持 120 秒，Gemini 改 660 秒（兩個間隔加 1 分鐘），否則會一直顯示過時。面板、選單列、通知與輪詢四處共用同一個值。
- 逾時、格式錯誤等失敗：1 分鐘後重試，之後 2、4、8 分鐘，最長 10 分鐘。
- 剛安裝或登入 `agy` 後，最多等 5 分鐘出現數字。重開 App 會立刻重試：Gemini 不再還原上次存的「下次抓取時間」（`ProviderPoller.swift` 的 `firstFetchDelay`）；上次成功不到 5 分鐘時仍照間隔等。

**升級時的舊資料**：載入 `snapshots.json` 時，丟掉沒有週期長度的 Gemini 資料。不丟的話，沒裝 `agy` 的人會一直看到 5 列舊 model、0% 與 PRO 徽章。

### 5.4 新訊息

| 情況 | 繁中 | English |
|---|---|---|
| 沒裝 | 安裝 Antigravity CLI（agy）後就能讀取 | Install the Antigravity CLI (agy) to read usage |
| 沒登入 | 在終端機執行一次 agy 並登入 | Run agy in Terminal and sign in |
| 版本太舊 | 請更新 Antigravity CLI（需 1.5.22 以上） | Update the Antigravity CLI (1.5.22 or later) |

官方文件寫明 App、IDE、CLI 共用登入（"signing in on one local surface shares your credentials across your local environment"），所以已登入 Antigravity 的人通常只要裝 CLI；**未在本機驗證**。

### 5.5 選單列圖示開關

- 新設定 `showMenuBarIcon`，預設開，升級後行為不變。
- 實際是否顯示＝`showMenuBarIcon` 或懸浮數字條關閉。從設定操作時，兩個入口不會同時消失。
- 圖示關閉時，「在選單列顯示用量」變灰不可按，原設定保留。
- 已試做（macOS 27，`MenuBarExtra(isInserted:)`）：程式隱藏 4 秒後 App 還活著，再打開圖示會回來。
- 試做發現：隱藏時系統會反覆回寫 `false`，不擋會卡在無限迴圈；加上「值沒變就不寫」後，整段只回寫 6 次。實作必須有這個防護。
- **未驗證**：使用者按住 Command 把圖示拖出選單列時，Apple 文件說只在選單列的 App 會被自動結束。第 9 節驗收第 8 條實測；若真的會結束，就只攔下「系統剛移除圖示」觸發的那一次，不能擋到面板的「結束」、登出與關機。
- 拖出圖示時若懸浮數字條是關的，自動打開懸浮數字條，避免沒有入口。
- 圖示與懸浮數字條都設為關時，圖示會顯示；此時重開 App 會打開懸浮數字條（既有行為，`AppModel.swift` 的 `onReopen`），圖示隨即隱藏。

## 6. 畫面示意

**面板**：用現有程式與今天實測的 Gemini 數字畫出（寬 340 pt，深色）。版面沿用 `DESIGN.md`，沒有新元件。

![Gemini 顯示 5 小時與每週兩列，各有時間刻度](2026-12-24-gemini-agy-usage-panel.png)

**設定**：

![設定頁新增「顯示選單列圖示」](2026-12-24-gemini-agy-usage-settings.png)

錯誤狀態沿用現有卡片：環顯示「–」，名稱下方一行次要文字（5.4 的訊息）。

AI 感檢查（`~/.claude/ui-quality.md` 第 3 節）：9 項都沒有新增問題，沒有新卡片、漸層、圖示或裝飾圖表。只屬於這個產品的一點：同一條上看得到「用掉多少」和「週期過了多少」，現在 Gemini 也有。

## 7. 開發文件

- `README.md`、`README.zh-TW.md`：Gemini 需要什麼、怎麼安裝登入；隱私段刪掉「讀行程清單、讀 CSRF token、連 `127.0.0.1`」，改寫成「執行官方 `agy`，由它自己連 Google 並寫入 `~/.gemini`」；設定與 FAQ 加圖示開關。
- `DESIGN.md`：刪除 Gemini 合併列，刻度適用兩家。
- `CHANGELOG.md`：Unreleased 加 Changed（Gemini 需要 `agy`，**升級後只裝 IDE 的人要另外安裝**）與 Added（圖示開關）。
- `docs/launch/*.md`：資料來源的說法改成官方 CLI。
- 建置與測試方式不變。

## 8. 工作拆分

| Batch | 任務 id | 類型 | 狀態 | 前置依賴 | 預計觸碰（目錄／共用檔） | 獨占資源 | 驗收依賴 | 認領主線 | 卡點 |
|---|---|---|---|---|---|---|---|---|---|
| A | rl-gemini-agy-usage | 後端、UI | todo | 無 | `Sources/UsageCore/{Antigravity,Polling,Display,Alerts}/`、`Sources/UsageCore/{IO,Model}.swift`、`Sources/Revlimiter/{AppModel,ProviderCardView}.swift`、`Resources/*/Localizable.strings`、`Tests/`、`scripts/fixtures/`、文件 | 無 | 無 | — | 等確認 |
| B | rl-menubar-icon-toggle | UI | todo | rl-gemini-agy-usage | `Sources/Revlimiter/{AppSettings,SettingsView,RevlimiterApp}.swift`、`Sources/UsageCore/Display/DisplayModel.swift`、`Resources/*/Localizable.strings`、`Tests/`、`README*.md`、`CHANGELOG.md` | 無 | 無 | — | 等 rl-gemini-agy-usage 合併 |
| C | collab-claude-quota-statusline（collab repo；D4 選推薦才做） | CLI | todo | 無 | `~/stnaley-claude/collab/collab/{quota,paths}.py`、statusline 腳本、測試 | 無 | 無 | — | 等 D4 |

- A 與 B 都改翻譯檔、`DisplayModel.swift` 和 README，所以依序做。C 在另一個 repo，可並行。
- 驗收例子：A＝Antigravity 沒開，面板仍顯示 Gemini 兩列且數字與 `agy usage` 相同。B＝關掉開關，選單列圖示消失，點懸浮數字條仍能開面板。C＝關掉舊版 Revlimiter 後，`collab snapshot` 仍印出 Claude 的 5h 與每週用量，Fable 印「未知」且不擋派工。
- 目前全機派工 3 支、上限 2，確認後先進 `collab queue` 排隊。

## 9. 驗收與風險

**驗收**

1. `swift build -Xswiftc -warnings-as-errors` 與 `swift test` 全過。
2. 5.2 每一列、第 4 節每個分支、版本比較（1.5.21、1.5.22、1.6.4、看不懂的字串）都有測試；測試不呼叫真的 `agy`。
3. Antigravity 沒開時啟動新版：面板兩個數字與同時間的 `agy usage --json` 差距在 1 個百分點內。
4. 開著 Antigravity、同一帳號：兩個數字與它的用量頁一致。需要開你的 Antigravity，會先跟你約。
5. 執行 11 分鐘：`usage` 執行 2–3 次（遇到額度重置多 1 次），`--version` 次數相同，沒有殘留行程、`~/.gemini/antigravity-cli/log` 沒有因此新增檔案。
6. `git grep -nE 'csrf|lsof|GetUserStatus' -- Sources` 沒有結果。
7. 四種錯誤訊息的中英文截圖。
8. 圖示開關：關、開、重開 App 後保留、懸浮數字條一起關時圖示回來、Command 拖出圖示後 App 仍在（懸浮數字條開、關各測一次）。從選單列面板裡關掉圖示時，設定已保存、App 正常。隱藏後 CPU 不升高。
9. 帶舊的 `snapshots.json` 升級且沒裝 `agy`：Gemini 卡片顯示「–」與安裝說明，沒有舊列。

**風險**

| 風險 | 處理 |
|---|---|
| 測試新版會覆寫舊版的 `snapshots.json`，影響 collab 讀額度 | 走查前備份並暫停舊版，走查後還原並重開舊版；時間挑沒有派工的時候 |
| `agy` 的 JSON 沒有承諾格式版本 | 缺關鍵欄位就顯示「資料格式改變」，不顯示錯的數字 |
| 靠 `sign in` 字樣判斷沒登入，文字可能會改 | 認不出時顯示「暫時讀不到」，不會誤報數字 |
| 條款沒有明說第三方 App 可以多頻繁執行 CLI | 頻率放低到 5 分鐘；用官方文件給腳本用的指令 |
| 只裝 IDE 的使用者升級後看不到 Gemini | 卡片直接寫要裝什麼，更新紀錄寫明 |

**還原**：兩支各是一個 merge commit，`git revert -m 1 <commit>` 即可。`snapshots.json` 的格式不變；舊版讀到新資料會照樣顯示（同樣的欄位）。

**需要你當次同意的事**：push 與發新版（建議 1.1.0），最後一次問。

## 10. 紅隊結果

紅隊 1 位（今天兩位制已用滿 2 次，合併兩個角度）。必改 6／已修 6／剩餘 0。

- 已修：升級後殘留舊資料、驗收次數與規格矛盾、D4 沒寫會少 Fable 額度、拖出圖示時可能沒有入口、重試等待時間寫錯、CPU 數字偏低。
- 可改也一併處理：第一次失敗改 1 分鐘重試、過時標示時機、刪除清單補全、讀取逾時、欄位全缺、從面板內關圖示、重開 App 的效果、通知延遲。
