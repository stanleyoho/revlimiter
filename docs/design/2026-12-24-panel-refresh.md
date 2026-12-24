# Revlimiter 面板改版（參考 Stanley 提供的介面）：開發規劃

- 日期：2026-12-24 ｜ 專案：`/Users/stanley/stanley-project/ai-usage-menubar` ｜ 任務檔：`/Users/stanley/stanley-project/tasks/2026-12-24-rl-panel-refresh.md`
- 狀態：已確認（2026-12-24，Stanley：「開工」，D1–D6 照推薦）
- 參考：Stanley 2026-12-24 提供的截圖 `/Users/stanley/Downloads/screenshot/CleanShot 2026-12-24 at 13.58.28.png`（別的產品的 Claude Code 卡片）。只學比例、層次與「時間進度刻度」，不複製它的配色、紫色底、文字與商標。

![現在 vs 提案](2026-12-24-panel-refresh-mockup.png)

示意圖原始檔：`docs/design/2026-12-24-panel-refresh-mockup.html`。數值取自本機 `~/Library/Application Support/Revlimiter/snapshots.json`：Codex 是 2026-12-24 05:59Z 的資料；Gemini 是 2026-12-21 02:59Z 的舊資料（重置時間 12-21 05:15Z 已過），示意圖畫的是「假設這份資料還沒過時」的樣子。照現有程式，現在的面板 Gemini 實際顯示 0%、「已 reset，等待更新」，底部多一行「資料 N 分鐘前」（`DisplayModel.swift:64-66`、`LimitRowView.swift:36`、`ProviderCardView.swift:72-73`）。

## 1. 要你決定的事

| # | 問題 | 推薦 | 理由與證據 | 其他選項與代價 |
|---|---|---|---|---|
| D1 | 進度條加「時間進度刻度」（週期已經過去多少） | 加 | 參考圖最有用的一點：一眼看出用得比時間快還慢。Codex 的週期長度 API 就有（`CodexParsers.swift:56` `limit_window_seconds`、`:151` `window_minutes`），只是目前沒存進 `UsageLimit`（`Model.swift:16-23`） | 不加：只改外觀 |
| D2 | Gemini 的刻度 | 先只畫 Codex；Gemini 等 `2026-12-24-rl-gemini-agy-usage` 改用官方 `agy usage --json` 時，有官方週期長度再畫 | Gemini 的 5 小時／每週是推測分類：新額度「6 小時內重置就算 5 小時」（`AntigravityParsers.swift:92-93`、`:130`），每週長度沒有來源。刻度畫錯比不畫更誤導 | 現在就照 5 小時／7 天畫：可能畫錯（未驗證） |
| D3 | Gemini 數字相同的多列合併成一列 | 合併：百分比與重置時間都相同的列合成「5 小時・5 個 model」，下面一行小字寫「這 5 個 model 數值相同：Carbon、Helium…」 | 最後一次抓到 Gemini 資料（`snapshots.json`，2026-12-21 02:59Z）時 5 列一模一樣（都是 34%、同一重置時間），佔掉面板大半。**未驗證**：這 5 個 model 是否真的共用同一個額度（程式是照 `family|resetTime` 分組，`AntigravityParsers.swift:122`），所以文字只寫「數值相同」，不寫「共用」 | 不合併：維持逐列 |
| D4 | 環形數字 | 只顯示數字（`28`），去掉 `%`，字放大；輔助說明（VoiceOver）仍讀「28%」 | 參考圖的做法，46pt 環裡放 `28%` 字太小（`RingView.swift:15-16` 12pt） | 保留 `%` |
| D5 | 顏色 | 正常用各家代表色（`Palette.swift:12-16` Codex `#3FB98A`、Gemini `#7B83EB`），達門檻用既有警告／危險色；不做漸層、不做紫色底 | 進度條現在用系統強調色藍（`LimitRowView.swift:13`），和環的顏色不一致；漸層屬 AI 感第 2 項 | 照參考做漸層：需要寫理由，沒有 |
| D6 | 卡片外框 | 拿掉每家的圓角灰底卡，改用細分隔線 | AI 感第 1 項（每塊都包成一樣的圓角卡，`ProviderCardView.swift:58`）；參考圖也是分隔線 | 保留卡片 |

D7（不用決定、照做）：標題右上角的 `↻ 倒數` 刪掉，因為每一列已經有倒數（`ProviderCardView.swift:35` 與 `LimitRowView.swift:18` 重複）。「Model-specific」區塊（`ProviderCardView.swift:43-50`）目前不會出現（沒有 provider 會填 `UsageLimit.model`，`git grep 'model:' -- Sources` 只有 `Model.swift`），維持不動、不為它寫測試。名稱「Gemini (Antigravity)」（`Model.swift:9`）與每家色點（`ProviderCardView.swift:24`，和選單列同一套識別）都保留；示意圖簡寫成「Gemini」只是版面示意。

## 2. 需求

- 要解決的問題：面板資訊對，但層次平（每列一樣大、環內字小）、看不出「用量相對時間的快慢」，Gemini 5 列重複。
- 做完的樣子：打開面板，每家一眼看到最緊的那個百分比（大數字環）、每個額度的倒數與百分比，以及 Codex 進度條上的時間刻度；Gemini 重複列合成一列。
- 不做：不改選單列圖示與文字（`MenuBarLabel.swift`、`MenuBarGlyph.swift`）、不改設定頁與 Insights 分頁、不改資料抓取、不加新顏色主題、不做 Gemini 刻度（D2）。

## 3. 架構

- `UsageCore`：
  - `UsageLimit` 加選填 `windowSeconds: Int?`（Codable 選填，舊的 `snapshots.json` 讀進來為 nil，不會壞）。`CodexWindow.limit` 填入（`CodexParsers.swift:27-30`），Antigravity 先不填。
  - `DisplayModel` 加 `elapsedFraction(limit, now) -> Double?`：`windowSeconds` 與 `resetsAt` 都有時回 `1 - (resetsAt - now) / windowSeconds`，夾在 0–1；缺一個回 nil（不畫刻度）。
  - `DisplayModel` 加 `mergeIdentical(limits, now) -> [LimitRow]`：同 group、同 `effectivePercent` 整數值、同 `resetsAt` 的列合併；合併列的百分比與顏色用成員裡最大的 `effectivePercent` 原始值；成員名取 id 的 `|` 前段（`AntigravityParsers.swift:122`），去掉開頭的「Gemini 」。
- `Revlimiter`（畫面）：`ProviderCardView`、`LimitRowView`、`RingView` 照第 6 節改；`PanelView` 不動結構。

```mermaid
flowchart LR
  P[CodexParsers / AntigravityParsers] -->|UsageLimit + windowSeconds| S[(UsageStore / snapshots.json)]
  S --> D[DisplayModel: mostCritical / elapsedFraction / mergeIdentical]
  D --> C[ProviderCardView]
  C --> R[RingView]
  C --> L[LimitRowView: 條 + 刻度]
```

## 4. 流程圖

```mermaid
flowchart TD
  A[一列額度] --> B{resetsAt 已過?}
  B -- 是 --> B1[百分比顯示 0，倒數顯示「已重置，等待更新」，不畫刻度]
  B -- 否 --> C{有 windowSeconds 與 resetsAt?}
  C -- 否 --> C1[只畫進度條，不畫刻度]
  C -- 是 --> D[算已過比例 0–1，畫刻度]
  D --> E{百分比 ≥ 警告門檻?}
  C1 --> E
  E -- 是 --> E1[環與條用警告／危險色；百分比文字維持主文字色]
  E -- 否 --> E2[用各家代表色]
  A2[舊 snapshots.json 沒有 windowSeconds] --> C1
  D --> F{資料過時? isStale}
  F -- 是 --> F1[刻度改成 35% 透明度，避免看起來像用得比時間慢]
  F -- 否 --> F2[刻度正常]
```

## 5. 規格細節

- 刻度：寬 2pt、比進度條上下各多 2pt、顏色 `Color.primary`（深色模式白、淺色模式黑）；比例 < 0.02 或 > 0.98 時不畫（貼邊看不出意義）。
- 進度條高 5 → 7pt；列標題字級 `.caption` → `.callout`，百分比加粗並用等寬數字。
- 環：直徑 46 → 52pt、線寬 5 → 4pt、數字 12pt → 19pt semibold，無資料仍顯示「–」（`RingView.swift:15`）。
- 合併規則（D3）：見第 3 節 `mergeIdentical`。標題「<5 小時｜每週>・N 個 model」，下一行次要文字「這 N 個 model 數值相同：…」；只有一列時照原樣。數值變動時列可能拆開或合回，列數跟著變，可以接受（每秒重繪本來就會更新）。
- 百分比文字一律主文字色（淺色模式警告色 `#E5A50A` 對白底對比約 2.2:1，不夠）；顏色只上在環與條。
- 新增翻譯鍵（`Resources/en.lproj/Localizable.strings`、`Resources/zh-Hant.lproj/Localizable.strings` 都要加）：合併列標題「%@ · %lld models」、成員說明「These %lld models show the same values: %@」、刻度的 VoiceOver 說明「%lld%% of this window has passed」；環的 VoiceOver 說明沿用百分比格式。
- 狀態文字（錯誤、資料過時、note）照舊顯示在卡片底部（`ProviderCardView.swift:66-77`）。
- 淺色模式、深色模式都要對；顏色只用既有 `Palette.swift` 與 `Severity` 的色（警告 `0xE5A50A`、危險 `0xE5484D`，`Palette.swift:35-36`）；方案徽章維持現在的 `Color.secondary.opacity(0.2)`（`ProviderCardView.swift:29`）。
- 不加註解（全域規則）。

## 6. 畫面示意

見上方圖（`docs/design/2026-12-24-panel-refresh-mockup.png`）。左：照現有程式重畫；右：提案（Codex 有刻度、Gemini 合併列、警告狀態示意）。依 D2，實作時 Gemini 的刻度先不畫（示意圖畫了是為了看樣子）。

AI 感檢查（`~/.claude/ui-quality.md` 第 3 節）：
1. 一樣的圓角卡：提案拿掉（D6）。
2. 無意義漸層／光暈：不做（D5）。
3. emoji／3D 圖示：無。
4. 風格混用：無新圖示。
5. 每列都有圖示／小標：每家只有一個色點（`ProviderCardView.swift:24`），是和選單列共用的識別，保留；每列不加圖示。
6. 區塊一樣大看不出重點：環數字放大成每家的重點。
7. 裝飾圖表：時間刻度有實際意義（快慢），環是最緊額度。
8. 空泛文案：無。
9. 換產品名也成立：時間刻度＋多 model 共用額度的合併列，是這個產品才有的資訊。
只屬於這個產品的一點：同一條上同時看到「用掉多少」和「時間過了多少」，而且 Gemini 多個 model 共用的額度只顯示一次。

## 7. 開發文件

- README 沒有面板截圖（`grep -n '<img\|!\[' README.md` 只有 icon 與 badge），不用更新。
- 寫 `DESIGN.md`（專案根目錄，目前沒有）：參考來源、顏色（Palette＋Severity）、字級、環與條的尺寸、刻度規則、不能做的事（漸層、紫色底、每列圖示）。

## 8. 工作拆分

| Batch | 任務 id | 類型 | 狀態 | 前置依賴 | 預計觸碰（目錄／共用檔） | 獨占資源 | 驗收依賴 | 認領主線 | 卡點 |
|---|---|---|---|---|---|---|---|---|---|
| A | rl-panel-refresh | UI、後端 | todo | 無 | `Sources/UsageCore/Model.swift`、`Sources/UsageCore/Codex/CodexParsers.swift`、`Sources/UsageCore/Display/DisplayModel.swift`、`Sources/Revlimiter/{ProviderCardView,LimitRowView,RingView}.swift`、`Tests/UsageCoreTests/*`、`Resources/en.lproj/Localizable.strings`、`Resources/zh-Hant.lproj/Localizable.strings`、`DESIGN.md` | 無 | 無 | rl-release-main | 等你確認本文件 |

一支 collab 任務；`2026-12-24-rl-gemini-agy-usage` 之後也會碰 `AntigravityParsers.swift` 與 `Model.swift`，兩支不並行，本支先做。

## 9. 驗收與風險

驗收：
1. `swift build -Xswiftc -warnings-as-errors && swift test` 全過，測試數 ≥ 235＋新測試（235 出處：2026-12-24 main ff6b675 主線實跑 `✔ Test run with 235 tests in 16 suites passed`，含參數展開）。
2. 新單元測試：`elapsedFraction`（正常、已重置、缺 windowSeconds、時間倒退夾到 0–1）、`mergeIdentical`（全同、百分比不同、重置不同、單列）、舊版 `snapshots.json`（無 `windowSeconds`）讀得進來。
3. 真實環境走查：建 app、用真實 `snapshots.json` 啟動，深色與淺色各截一張面板，比對本文件示意圖；Codex 刻度位置＝（windowSeconds − 剩餘秒數）/ windowSeconds，誤差 < 2%；資料過時時刻度變淡。
4. 走查照 `~/.claude/ui-quality.md` 第 3 節逐項檢查並附截圖。

風險：
- 面板開關時進度條閃爍（`LimitRowView.swift:23-24` 既有註解說明不用 `ProgressView` 的原因）：刻度也用固定色的形狀畫，不用系統元件。
- 打開面板需要點選單列，自動截圖可能要 computer-use；做不到時改用 SwiftUI `ImageRenderer` 在測試外的暫存程式渲染（不進 commit）。
- 刻度意義需要使用者理解：第一次看可能不懂。對策：刻度的 VoiceOver 說明與 tooltip 寫「週期已過 62%」（未驗證 popover 內 tooltip 是否顯示）。
- 刻度用現在時間、百分比可能是舊資料：用 `isStale` 時刻度變淡處理（第 4 節）。

## 10. 紅隊結果

紅隊 2 位（事實與數字、使用者與邊界）。發現必改 4（合併後 3）／已修 3／剩餘 0。
- 已修：「現在」示意的 Gemini 數值是 12-21 舊資料、實際顯示 0%（已註明）；「共用額度」未驗證（改成「數值相同」並標未驗證）；漏列翻譯檔（加進第 8 節並列翻譯鍵）。
- 可改也一併處理：Model-specific 區塊不會出現（維持不動）、過時資料刻度變淡、合併列用最大值、淺色模式警告色對比不足（百分比文字不上色）、驗收公式不寫死 7 天、測試數附出處、README 不用改、示意圖改用 Palette 顏色、名稱與色點保留。
