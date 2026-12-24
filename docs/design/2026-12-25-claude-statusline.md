# Claude 用量改從官方 statusline 讀：開發規劃

- 日期：2026-12-25 ｜ 專案：`/Users/stanley/stanley-project/ai-usage-menubar` ｜ 任務檔：`/Users/stanley/stanley-project/tasks/2026-12-25-rl-claude-statusline.md`
- 狀態：已確認（2026-12-25，Stanley：「都照推薦，開工」，D1、D2 照推薦）

## 1. 要你決定的事

| # | 問題 | 推薦 | 理由與證據 | 其他選項與代價 |
|---|---|---|---|---|
| D1 | 怎麼接上 Claude Code | 設定頁一個開關，打開時由 Revlimiter 自動修改 `~/.claude/settings.json` 的 `statusLine`，先備份；你原本的狀態列照常顯示，關掉就還原 | Claude Code 只會把用量交給 `statusLine` 設定的指令，一定要改這個設定。原型實測：原狀態列的輸出與結束碼不變 | 只給一段指令讓使用者自己貼：App 不碰設定檔，但多數人不會裝，貼錯會讓狀態列變空白 |
| D2 | 做完後要不要直接推上 GitHub 並發佈 1.1.0 | 要；驗收全過就推 main 並發佈，內容含 Gemini 新抓法、選單列圖示開關、Claude 用量 | 本機 main 已有 8 個未推的 commit，一次發佈使用者只要更新一次 | 只推不發佈，或全部先留在本機，你試用後再說 |

## 2. 需求

- **問題**：12-03 移除了用登入權杖查 Claude 用量的做法（commit `8410c36`，依據 `docs/research/2026-12-03-claude-terms.md`）。Mac 換成新版後，看用量的 App 看不到 Claude。
- **Stanley 2026-12-25**：「這是專門看usage app跟collab 沒有關係」「補上用 statusline 取得5 小時和每週的用量與重置時間」。
- **做完的樣子**：打開開關，用一次 Claude Code，面板最上面出現 Claude 卡片，有「5 小時」「每週」兩列，各有百分比、倒數與時間刻度；懸浮數字條、選單列、超過門檻的通知也一併支援。
- **不做**：不讀權杖、不連 Anthropic、不在背景啟動 `claude`；沒有 Fable 週額度與方案名稱（statusline 沒有提供）；不依賴 collab，也不改 collab。

## 3. 架構

現在 `ProviderID` 只有 `codex`、`antigravity`（`Sources/UsageCore/Model.swift`）。新增 `claude`，來源是 Claude Code 自己送出的資料。

```mermaid
flowchart LR
  CC[Claude Code] -- 狀態列 JSON --> SH[revlimiter-statusline.sh]
  SH -- 原封不動轉交 --> OLD[使用者原本的狀態列指令]
  OLD -- 文字 --> CC
  SH -- 只存用量與時間 --> F[(claude-usage 資料夾)]
  F -- 每 30 秒讀 --> APP[Revlimiter]
```

| 元件 | 負責 |
|---|---|
| `~/.claude/revlimiter-statusline.sh` | 從輸入取出 `rate_limits` 存檔，再執行原本的指令。只用 macOS 內建的 `plutil`，不需要 `jq` |
| `~/Library/Application Support/Revlimiter/claude-usage/` | 每個 Claude Code session 一個小檔，權限 0600 |
| `ClaudeStatusLineInstaller` | 開關打開時備份並改設定；關掉時還原 |
| `ClaudeProvider` | 讀資料夾、挑出最新的有效數字 |

## 4. 流程圖

打開與關掉開關：

```mermaid
flowchart TD
  ON[打開開關] --> R{settings.json 讀得懂、是一般檔案}
  R -- 否 --> E[不改檔，開關彈回，顯示原因]
  R -- 是 --> B[備份，放入腳本]
  B --> W[只換 statusLine 的指令，其他內容不動]
  W --> V{寫入前重新解析，其他設定完全相同}
  V -- 否 --> E
  V -- 是 --> OK[完成：等 Claude Code 下一次回應]
  OFF[關掉開關] --> Q{目前指令還是我們寫的}
  Q -- 是 --> BACK[換回原本的指令；原本沒有就移除]
  Q -- 否 --> K[不改設定，停止讀取並刪資料夾，顯示說明]
```

顯示用量：

```mermaid
flowchart TD
  P[每 30 秒讀資料夾] --> H{有有效資料}
  H -- 沒有 --> N[卡片：用一次 Claude Code 後就會出現；設定頁附說明連結]
  H -- 有 --> S[5 小時、每週各取最新一期的最高值]
  S --> T{超過 30 分鐘沒更新}
  T -- 否 --> G[正常顯示]
  T -- 是 --> D[變淡並寫資料是幾分鐘前]
```

## 5. 規格細節

### 5.1 官方欄位
來源 <https://code.claude.com/docs/en/statusline>（2026-12-25 查）：

- `rate_limits.five_hour`、`rate_limits.seven_day` 各有 `used_percentage`（0–100）與 `resets_at`（Unix 秒）。
- 只有 Pro、Max、Ultra 訂閱者有，而且要等 session 第一次回應後才出現；兩個視窗可能各自缺席。
- 使用者還沒信任資料夾，或設了 `disableAllHooks` 時，狀態列不會執行，也就沒有資料。

### 5.2 腳本
- 輸入原封不動交給原本的指令（以參數傳入），輸出與結束碼照原樣傳回。記錄失敗時不印任何字，不影響狀態列。
- 只存版本、取樣時間、`rate_limits`；不存路徑、對話、模型。`session_id` 只當檔名，含英數字與 `-` 以外的字元就不存。
- 取樣時間用對話紀錄檔的修改時間；找不到紀錄檔就不存。這個時間只用來判斷是否過時，不用來挑數字（切換權限模式等動作也會更新紀錄檔）。
- App 執行時每次讀取都更新資料夾裡的 `active` 標記檔。標記不存在或超過 24 小時沒更新，腳本就只轉交、不存檔。所以 App 移除後最多再記錄 24 小時，狀態列照常。腳本不建立資料夾。
- 先寫暫存檔再改名。Claude Code 可能中途取消腳本而留下暫存檔，由 App 一起清。
- 實測每次多約 0.1 秒（10 次 0.958 秒，機器忙碌時）。

### 5.3 改設定檔
- 只替換 `statusLine.command` 那一段文字，保留排版、順序與其他設定；沒有 `statusLine` 就插入一段。
- 寫入前重新解析，除 `statusLine` 外必須與原本完全相同，否則放棄。檔案在過程中被改過也放棄。
- 備份為 `~/.claude/settings.json.before-revlimiter`；已有備份就加時間，不覆蓋。
- 指令已經是我們的就不重複包。`settings.json` 是符號連結時改連結指到的檔，連結保留。
- 有設 `CLAUDE_CONFIG_DIR` 的使用者不支援自動接上，README 寫手動做法。
- 專案自己設了 `statusLine` 時，會蓋過使用者設定，在那個專案裡不會記錄；README 寫明。

### 5.4 讀取規則

| 輸入 | 結果 |
|---|---|
| 多個 session 的檔案 | 每個視窗先取重置時間最晚的；相差 60 秒內視為同一期，取百分比最高的（同一期內用量只會增加） |
| 重置時間比現在晚超過該視窗長度＋1 小時 | 略過 |
| 視窗缺席 | 不顯示那一列，不當成 0% |
| 百分比不在 0–100、不是數字、重置時間無效 | 略過那一筆 |
| 取樣時間在未來超過 60 秒 | 略過 |
| 重置時間已過 | 顯示 0%，沿用現有規則（`DisplayModel.effectivePercent`） |
| 檔案損壞、是連結、不是一般檔案 | 略過，不影響其他檔 |
| 超過 8 天沒更新的檔、超過 1 小時的暫存檔 | 由 App 刪除（只限自己資料夾內、檔名符合格式的檔） |
| 開關關閉 | 停止讀取、刪除 `claude-usage` 資料夾、清掉記憶體與 `snapshots.json` 裡的 Claude；卡片、數字條、通知都不再出現，重開 App 也不會回來 |

### 5.5 我的決定
- 開關預設關閉，不會有人升級後設定檔被自動改掉。你這台做完後我會幫你打開。
- 過時門檻 30 分鐘。閒置時本來就不會更新，沿用 Codex 的 2 分鐘會幾乎一直是淡的。
- 設定頁開關下方加「一直沒出現？」連到 README，列出沒有資料的原因：不是訂閱方案、還沒信任資料夾、`disableAllHooks`、專案自己的狀態列。
- 卡片順序 Claude、Codex、Gemini，顏色 `#D97757`，圖示用移除前的那張；都與舊版相同。

### 5.6 會改到的檔案
新增 `Sources/UsageCore/Claude/`（讀取、安裝、腳本內容）與測試；修改 `Model.swift`、`BackoffPolicy.swift`、`DisplayModel.swift`、`AppModel.swift`、`AppSettings.swift`、`SettingsView.swift`、`PanelView.swift`、`MenuBarLabel.swift`、`Palette.swift`、`PanelSnapshot.swift`、`ProviderPoller.swift`、`UsageStore.swift`、`SnapshotFile.swift`、兩個 `Localizable.strings`、`Resources/ProviderIcons/claude.png`、第 7 節的文件。

## 6. 畫面示意

![示意圖](2026-12-25-claude-statusline-mockup.png)

左：面板正常。中：剛打開、還沒有資料。右：設定頁新增的開關。面板寬 340 pt，沿用 `DESIGN.md` 的樣式，沒有新風格。

## 7. 開發文件

- `README.md`、`README.zh-TW.md`：Claude 用量怎麼打開、讀寫哪些檔、手動接法、移除前先關開關；改寫第 186–187 行「不顯示 Claude Code 用量限制」。
- `SECURITY.md`：會改 `~/.claude/settings.json`、存了什麼。
- `CHANGELOG.md`、`DESIGN.md`（色票）、`CONTRIBUTING.md`（走查步驟）、`docs/launch/`（文案與字數）。
- 啟動、測試、發佈方式不變。

## 8. 工作拆分

| Batch | 任務 id | 類型 | 狀態 | 前置依賴 | 預計觸碰 | 獨占資源 | 驗收依賴 | 認領主線 | 卡點 |
|---|---|---|---|---|---|---|---|---|---|
| A | rl-claude-statusline | 後端、UI | todo | 無 | 第 5.6 節 | 無 | 無 | t3bk | — |

一支做完：腳本、設定修改與畫面要一起才能驗收。

## 9. 驗收與風險

**驗收**
1. 打開開關後，你原本的狀態列看起來和之前一樣；`settings.json` 只有 `statusLine` 不同。
2. 用一次 Claude Code，1 分鐘內出現 Claude 卡片，數字與 `/usage` 相同（可差 1 個百分點）。
3. 打開到關掉之間沒有別的程式改過 `settings.json` 時，關掉後與打開前逐位元組相同；有改過時，只還原 `statusLine`，其他改動保留。
4. 沒有狀態列、已有狀態列、指令含引號與中文、設定檔壞掉、設定檔是連結，各有測試。
5. 腳本輸入是壞資料、沒有 `rate_limits`、資料夾不存在、標記過期時，原狀態列照常，也不寫檔。
6. 閒置 session 帶著較低的舊百分比重跑時，畫面仍顯示較高的新值。
7. 資料檔裡沒有路徑、對話或帳號。

**風險與還原**

| 風險 | 處理 |
|---|---|
| 改壞 Claude Code 設定 | 寫入前比對、備份、失敗就不改；還原＝關開關，或複製備份 |
| 直接刪掉 App、沒先關開關 | 腳本留在 `~/.claude/`，原狀態列照常；24 小時後不再記錄。README 寫清除方法 |
| 別的工具之後又包一層 | 關開關時認得不是自己的指令，不動它並顯示說明 |
| 條款 | 用的是官方文件列出的 statusline 欄位，不碰權杖。12-03 研究也註明：長期存在獨立 App 的用途仍可向官方確認，**尚未確認** |
| Anthropic 在一期中途把用量歸零或調低 | 會顯示較高的舊值，直到該期重置；少見，記為已知限制 |
| Claude Code 日後改欄位 | 讀不到就不顯示，不會顯示錯的數字 |

**需要授權**：D1（修改你的 `~/.claude/settings.json`）、D2（推 GitHub、發佈新版）。

## 10. 紅隊結果

2026-12-25 派 1 位（合併兩個角度）：必改 2／已修 2，可改 5／已修 5，誤報 0，剩餘 0。

- 已修必改：App 移除後腳本仍會記錄；閒置 session 的舊數字可能蓋過新數字。
- 未驗證：真的 Claude Code session 接上腳本，實作驗收時做。
