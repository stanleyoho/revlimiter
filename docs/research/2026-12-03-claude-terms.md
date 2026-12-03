# Revlimiter 1.0.0 的 Claude Code 整合與 Anthropic 條款

## 非法律意見

本報告供 Revlimiter 1.0.0 發佈決策參考，非法律意見。查詢日期為 2026-12-03，程式與發佈文件以基準 `a2d04f4` 為準。

建議 1.0.0 移除 Claude 整合，同步調整發佈文案。現行做法直接重用 Claude Code 的登入權杖，官方公開資料未給只讀用量的例外。官方 statusline 是日後恢復部分額度功能的候選，但首次資料取得、閒置時的時效和方案覆蓋都有差異。[S1][S2][S4]

## 條款原文

Revlimiter 透過 macOS Keychain 取得 Claude Code OAuth 登入資料，解析 access token 後用 Bearer 驗證向 Anthropic 發出 `GET /api/oauth/usage`。它查詢帳號限額，沒有代送模型提示。另有預設關閉的 Insights，在啟用後掃描本機 Claude Code 工作紀錄，計算用量歷史等統計，無須連網。這兩條資料流的條款風險不同。程式定位見 `Sources/UsageCore/Claude/ClaudeProvider.swift:17`、`Sources/UsageCore/Claude/ClaudeProvider.swift:29`、`Sources/UsageCore/Claude/ClaudeParsers.swift:13`、`Sources/UsageCore/Insights/InsightsScanner.swift:76`，公開說明見 `README.md:42`、`README.md:104`、`README.md:132`、`README.md:139`、`README.md:142`。

### Claude Code Legal and compliance

「Authentication and credential use」文段原文節錄。查詢 2026-12-03。[S1] [Claude Code Docs](https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use)

> Moreover, developers may not collect, store, or intermediate Claude.ai credentials or session tokens

OAuth 用於 Claude Code 和 Anthropic 原生程式的正常使用。文件另說第三方開發者不得在自家程式提供 Claude.ai 登入，或代使用者透過 Free、Pro、Max、Ultra 方案憑證送請求，也限制開發者收集、儲存或居間處理憑證。文件另保留終端使用者自行登入未修改 Claude Code 二進位的方式，並對把該二進位整合進產品列出商業條款與條件。就請求內容而言，條文未區分代使用者發模型請求與只讀用量，亦未針對 Revlimiter 的本機取用憑證給例外。macOS 授權提示控制本機存取，未回答 Anthropic 是否允許該資料流。[S1][S11]

**與 12-02 報告比對。** `docs/research/2026-12-02-promotion-monetization.md:35` 所引的請求路由與憑證限制，與 12-02 報告一致。現行頁面在 session tokens 後接續說明必須走 Anthropic 自己的登入流程，並另列自用 API key、未修改原生二進位與可不預告執法等脈絡。前報所引的是節錄，無法據此判定上述補充何時加入。[S1]

### Consumer Terms of Service

第 3 節第 7 項節錄。頁面生效日 2025-10-08，查詢 2026-12-03。[S2] [Anthropic Consumer Terms](https://www.anthropic.com/legal/consumer-terms)

> to access the Services through automated or non-human means, whether through a bot, script, or otherwise.

項目前半保留 Anthropic API key 或 Anthropic 明確允許的例外。第 3 節另限制未經允許的抓取及未授權存取，第 2 節限制和他人分享帳戶登入資訊或憑證。第 3 節第 7 項以自動存取服務為範圍，條文未區分代使用者發模型請求與只讀用量。單機、只讀與取得使用者同意，均未出現在該項所述例外。`docs/research/2026-12-02-promotion-monetization.md:39` 的完整句及例外條件與 12-02 報告一致。Claude Code 文件把 Free、Pro、Max、Ultra 列在消費者條款，Team、Enterprise 和 API 使用者列在商業條款。[S1][S2][S11]

### Usage Policy

「Do Not Abuse Our Platform」節錄。頁面生效日 2026-11-12，查詢 2026-12-03。[S3] [Anthropic Usage Policy](https://www.anthropic.com/legal/aup#do-not-abuse-our-platform)

> Resell, proxy, or otherwise provide access to Claude through unauthorized means, including services that route requests through consumer subscriptions

同一項也提到冒稱正在使用的產品或用戶端。同節另外限制未經事先授權、故意繞過或干擾平台限制或防護的行為。這一項描述的是透過未授權方式提供 Claude 存取，明列以消費者訂閱路由請求的服務。條文未區分代送模型與只讀用量，也未明列讀限額本身屬於轉售或代理。Revlimiter 的主要疑慮仍是上面兩份文件的憑證與自動存取限制。12-02 報告的 Anthropic 段落未引本項，本次新增。[S1][S2][S3]

## 執法紀錄與官方說法

| 證據 | 支持的結論與適用範圍 |
| --- | --- |
| 2026-01-09，VentureBeat 引述 Anthropic 對媒體的說法（二手） | 報導指 Anthropic 已實施技術措施，防止第三方偽裝原生 Claude Code 以存取模型；OpenCode 使用者回報模型請求中斷（二手）。資料指向 harness 的模型請求，未證實對選單列用量工具有相同措施，也不足以歸因個別帳號停權。[S12][S13] |
| 2026-03-19，OpenCode 維護者合併 commit `1ac1a02` | commit 標題將改動歸因於 Anthropic 法務要求，diff 移除內建 OAuth 外掛及 Claude Code 特定提示、標頭與登入說明。這是專案撤下模型整合的第一手紀錄。法務來函與其適用範圍未公開，未驗證讀用量是否包含在內。相關 PR 無法以查詢工具開啟，工具未回報 HTTP 狀態碼，改以合併 commit 核對。[S14][S15] |
| 2026-10-30，OpenCode v2.2.3 與新整合設計 | 專案之後發佈透過官方 Claude Agent SDK 啟動本機 Claude Code 的新路徑。設計說明由官方 CLI 處理登入，不由 OpenCode 讀取已儲存登入或介入 HTTP。這是另一種資料流，未證明 Revlimiter 的直接 OAuth 用量請求獲准。[S16][S17] |
| Anthropic 官方文件與公開 issue | 2026-08-17，Claude Code repo 協作者公開確認 statusline 腳本可用五小時及七天限額欄位呈現用量或觸發自訂邏輯，並稱互動 `/usage` 顯示相同數據。當時回覆列 Pro／Max，現行官方文件亦列 Ultra。[S4][S5][S29] 2026-06-15 的官方計費更新宣布暫緩當時的計量變更，並說明 Claude Agent SDK、`claude -p` 及第三方 App 用量（“third-party app usage”）當時仍計入訂閱限額。10-07 更新再次確認以 Claude 方案登入時，SDK 與 `claude -p` 的用量仍計入訂閱。[S18] OAuth 憑證使用應另依 Claude Code 認證規定判斷，計費說明未授權第三方 App 重用 OAuth 憑證。[S1] 公開查詢未找到 Anthropic 人員明確批准或禁止獨立狀態工具重用 OAuth 呼叫用量端點。第三方開發者在官方 repo 提出的 issue #21943 也未得到此授權答覆，該串社群留言是二手資訊。[S19] |

## 競品

| 工具與版本 | 資料來源及變更證據 |
| --- | --- |
| CodexBar v0.85.0 | macOS App 的自動來源依序嘗試 OAuth、原生 Claude Code CLI（PTY 擷取 `/usage`）及網頁來源。OAuth 重用 Claude Code 登入；網頁來源使用瀏覽器匯入或使用者提供的 session cookie，以取得期間與重置資訊。本機 JSONL 另外估算 token 與 API 成本，不用來計算訂閱消耗百分比。2026-11 的 PR #5082 調整 OAuth Keychain 預檢與代為更新憑證的觸發時機以處理反覆提示，該版仍提供 OAuth。未找到此變更由條款更新或 Anthropic 要求所致。[S20][S21][S22] |
| QuotaBar（`mcmakdonal/QuotaBar`） | README 說明使用本機 Claude Code 憑證，檔案不可用時採 Keychain，向 Anthropic 用量端點查詢。未找到因條款而修改 Claude 路徑的證據。[S23] |
| Clawd on Desk（桌面硬體搭配本機工具） | 專案指南描述預設關閉的 Claude Code 用量來源。使用者開啟後，Clawd 自己的腳本透過 Claude Code 官方 statusline 介面取得額度與 context 資料，再以 loopback 送給應用程式。指南說明這條路徑無須 token、cookie 或額外 Anthropic 查詢，並主動放棄未文件化端點與逐模型額度。未找到這是因收到執法要求。[S24] |
| Claude Usage Bar（SwiftBar 外掛） | 維護者版本紀錄顯示，先用本機 `ccusage`，再改 OAuth 端點，後因端點限流更換來源。v0.5 採用原生 CLI 未文件化的 `get_usage` 控制請求，維護者稱可讀五小時、七天及逐模型額度，並免除模型推論及 Keychain 讀取。README 驗證版為 2.1.220，本次未驗證此介面在 2.1.334 的行為。專案所述改法原因是限流及資料需求，未找到條款變更或停用要求的紀錄。[S30] |

## 替代路徑

### a. 只讀本機工作紀錄

- **條款依據**：使用者啟用後在本機處理資料，這個設計沒有代用戶憑證或對 Anthropic 發出請求，因此較少涉及 [S1][S2] 的憑證與自動存取限制。官方文件未承諾 JSONL 是穩定的配額介面。[S4][S7]
- **能拿到什麼**：可算本機記錄中的時間、模型與 token。無法可靠取得方案上限百分比、服務端重置時間或跨裝置／Claude 網頁的完整用量。重複記錄、漏記、不同模型與快取的計量差異都會影響推估。沒有官方分母與對齊的對照數列，百分點誤差無法量化。
- **實測或未驗證**：附錄 A 的 58,469 筆抽樣中，12,921 筆含模型及 token usage，配額欄位命中 0 筆。後續可把去重後 token 走勢與同一方案、同一時間窗的官方 `/usage` 多時點對照，所量出的誤差僅適用於該樣本。
- **實作代價**：低至中。沿用 `Sources/UsageCore/Insights/InsightsScanner.swift:76` 與 `Sources/UsageCore/Insights/InsightsParsers.swift:51`，明確標為本機 token 歷史，避免沿用百分比 UI。

### b. 官方 statusline JSON（靜態檢查 2.1.334）

- **條款依據**：由使用者配置 Anthropic 官方的 statusline 腳本介面，只擷取 CLI 已提供的欄位。這條路徑不需 Revlimiter 讀取權杖或直接向 Anthropic 發請求。公開文件描述腳本介面，將輸出長期保存在獨立 App 的具體用途仍可向官方確認。[S1][S4][S5]
- **能拿到什麼**：五小時及七天視窗各有 `used_percentage` 與 Unix 秒 `resets_at`。文件指 claude.ai Pro、Max、Ultra 或支援 spend limit 的 Claude apps gateway 才可能有 `rate_limits`，且須等 session 第一次 API 回應。各視窗可獨立缺席、到期剔除。無文件化逐模型週限額或訂閱方案標籤。Gateway 的 `spend_limit` 有自己的語意，context 百分比則是上下文容量。[S4][S5]
- **實測或未驗證**：PATH 的預設版本是 2.1.335，附錄 B 使用既有的 2.1.334 二進位做靜態檢查，確認兩個視窗的欄位與條件發送。登入帳號的實際 stdin 未驗證。可在隔離工作樹以單次 `--settings` 配置只輸出欄位存在性及相對重置時間的腳本，觀察正常使用首個 API 回應前後、視窗到期與缺欄。
- **實作代價**：中。須處理 opt-in、既有自訂 statusline、快照寫入原子性與多個 session 更新順序。只存允許的限額欄位與樣本時間，處理啟動時未有快照及過期顯示。禁止把缺值呈現為 0%，也不為更新快照在背景喚起 CLI。

### c. Claude Code 內建 /usage 與 CLI 輸出

- **條款依據**：由使用者手動在未修改、原生登入的 CLI 執行 `/usage` 是官方文件描述的操作。若 App 自行啟動同一 CLI 並透過 PTY 或 print mode 擷取，是否仍屬此用途下的正常使用、可否定時執行，公開文件未明確允許。使用自己的登入、執行未修改的 CLI、遵守產品整合要求及是否代為自動觸發，都須一併確認。[S1][S2][S6][S18]
- **能拿到什麼**：官方文件描述互動 `/usage` 可查看方案限額、session 成本及活動資訊，具體欄位依方案與帳號狀態而異。主線以 2.1.335 實測 print mode，只取得用量組成、請求與 session 統計及各項占比，沒有五小時／週上限百分比或重置時間。未確認有可供外部程式依賴的機器可讀配額格式。[S6][S10]
- **實測或未驗證**：附錄 C 記錄主線的 2.1.335 `claude -p "/usage"` 實測。指令以 0 結束，輸出 25 行，配額關鍵字掃描 rc=1。2.1.334 的靜態字串無法證明 print mode 會輸出配額。互動 `/usage` 的 PTY 擷取仍未驗證，可在確認 CLI 副作用後，用獲授權測試帳號於隔離環境手動觸發，確認可見欄位、語系及缺欄情形。定期擷取要先取得 Anthropic 書面說明。
- **實作代價**：中至高。需有 CLI 安裝與登入前置條件，處理超時、登入提示、終端樣式、版本及語系變動。失敗應顯示不可用，避免常駐自動重試。

### d. Claude Code hooks／OpenTelemetry

- **條款依據**：官方提供 hooks 與 OpenTelemetry 作為可由使用者／管理者配置的介面。使用文件化事件或本機收集器可免除訂閱憑證重用。需控制 hook/telemetry 擷取範圍，以免記錄提示、工具資料或帳號識別資訊。[S1][S7][S8]
- **能拿到什麼**：hooks 主要提供執行生命週期資料，例如事件類型和本機 transcript 位置。OTel 有 session 統計、`claude_code.token.usage`、模型與估算成本等。所核對的 hook 及計量文件未提供個人訂閱的方案消耗 % 和重置時間。[S7][S8]
- **實測或未驗證**：未驗證。以獨立本機 collector 只收 metrics，在測試 session 檢查欄位與去識別，並確認沒有外部匯出。
- **實作代價**：中至高。須配置收集器、指標聚合與缺資料顯示，並容許使用者已配置的 hooks／exporter 繼續運作。

### e. Anthropic API key 的 Usage／Admin API

- **條款依據**：Consumer Terms 的自動存取項有 Anthropic API key 例外。組織報表需使用官方文件規定的管理或分析憑證與適用商業條款。普通模型 API key 的身分與報表權限不同。[S2][S9][S11][S25]
- **能拿到什麼**：Console 組織可查歷史 tokens、請求數及成本。現行 Usage and Cost Analytics API 也支援符合資格的 Claude Enterprise 組織，以適當 Analytics API key 存取。舊 Usage and Cost API 偏 Console 組織，官方指出 claude.ai Team 計畫無 Admin API。即使部分訂閱另有連結 Console 的 API credits，個人訂閱五小時／七天限額百分比與重置時間仍不在這些報表的文件化範圍。[S9][S18][S25]
- **實測或未驗證**：未驗證。另以獲授權的 Console 測試組織及最小可用權限核對欄位與資料延遲。以個人訂閱為目標時 n/a，缺少對應的公開配額報表。
- **實作代價**：中至高。需另設管理憑證佈署與更新機制、分頁和延遲提示，屬組織成本／用量功能。

### f. 網頁 cookie 或手動輸入

- **條款依據**：由 App 讀取、接收或重用 claude.ai session cookie 仍涉及 session 憑證與網頁自動存取。使用者自行抄錄官方 Usage 頁面的數字，讓 App 只接收 % 與時間，則沒有這條憑證或網頁存取資料流。[S1][S2][S26]
- **能拿到什麼**：官方 Usage 頁會依方案顯示五小時與每週限額進度及重置，適用時有逐模型上限。第三方 Web 路徑有競品實作紀錄，登入、欄位與自動化可用性不保證。手動數字是當下快照，未更新時會過期。[S20][S26]
- **實測或未驗證**：兩案均未用登入帳號實測。cookie 路徑須先獲 Anthropic 明確授權再查。手動路徑可用合成資料驗證百分比界限、時區、過期狀態及無網路請求。
- **實作代價**：cookie 高，涉及憑證安全和站點變更。手動低至中，須有輸入、資料時間與刪除入口，更新由使用者負責。

### g. 取得書面許可後維持現狀

- **條款依據**：Consumer Terms 有明確允許的例外，Claude Code 文件把認證方式疑問導向 Contact sales。書面回覆須由有權窗口確認此產品的精確資料流，並涵蓋適用條款與帳號方案。回覆前風險等同現況。[S1][S2][S27]
- **能拿到什麼**：若允許且端點行為延續，可維持目前解析出的五小時、全模型／適用逐模型週限額 %、重置時間及方案標籤。許可範圍不必然含服務穩定性承諾。
- **實測或未驗證**：未取得書面許可，未呼叫端點。可先讓 Anthropic 確認憑證來源、端點、支援方案、讀取頻率與可否公開發佈，再按所授範圍驗證。
- **實作代價**：原樣保留的程式工作量最低，可能仍須按回覆調整憑證或輪詢。取得許可時間未知。

## 三案代價

工時為規劃估計，以單人開發及驗證計，不含官方回覆時間。以下行號均以 `a2d04f4` 為準。

| 方案 | 程式工作量 | 使用者影響 | 條款風險 | 要同步的文件 | 對 1.0.0 的影響 |
| --- | --- | --- | --- | --- | --- |
| 保留現狀 | 原樣為 0 天。若有書面條件，於 `Sources/UsageCore/Claude/ClaudeProvider.swift:17`、`Sources/UsageCore/Claude/ClaudeProvider.swift:29`、`Sources/UsageCore/Claude/ClaudeParsers.swift:13` 核對憑證與查詢契約。 | 保持現有 %、重置、方案標籤及可選 Insights。仍可能遇到 Keychain 提示、登入到期或查詢失敗。 | 高。現況直接重用 OAuth。若書面確認授權，風險取決於授權範圍、支援和撤回條件。[S1][S2][S3] | 若獲准，在 `README.md:42`、`README.md:104`、`README.md:132`、`README.md:139` 及 `README.zh-TW.md:42`、`README.zh-TW.md:104`、`README.zh-TW.md:132`、`README.zh-TW.md:139` 按許可條件說明。重核發佈宣稱 `docs/launch/posts-en.md:10`、`docs/launch/posts-zh-TW.md:7`、`docs/launch/repo-metadata.md:3`，記錄決策於 `docs/launch/checklist.md:3` 及 `docs/research/2026-12-02-promotion-monetization.md:43`。 | 立即保留的排程最短、風險最高。以授權為門檻時，T−7 前須收到書面回覆，回覆時間未知。 |
| 改用 b. statusline | 約 3–5 天。替換 `Sources/Revlimiter/AppModel.swift:55` 的 provider，於 `Sources/Revlimiter/AppModel.swift:81` 過濾舊 OAuth 快照，沿用 `Sources/UsageCore/Model.swift:17` 的窗口模型及 `Sources/UsageCore/Display/DisplayModel.swift:71` 的呈現，移除原憑證及請求路徑。 | 使用者需 opt-in 並保留既有 statusline 設定。資料有五小時與七天窗口時才顯示，可能隨 CLI 活動而延遲，會少逐模型限額及方案標籤。可保留本機 Insights。 | 低於保留案。使用文件化介面、無 App 直接查詢，仍須確認獨立應用程式持久化及分發用途，避免把工具包做成背景 Claude 用戶端。[S1][S4] | 更新兩份 README 的能力、安裝及隱私說明（`README.md:29`、`README.md:42`、`README.md:132`、`README.md:139`、`README.zh-TW.md:29`、`README.zh-TW.md:42`、`README.zh-TW.md:132`、`README.zh-TW.md:139`）。修正 `docs/launch/posts-en.md:10`、`docs/launch/posts-zh-TW.md:7`、`docs/launch/repo-metadata.md:3`、`docs/launch/checklist.md:3` 與 `docs/research/2026-12-02-promotion-monetization.md:43` 的資料來源及方案覆蓋。 | 需要排入相容性與實機驗證。T−7 前若尚未確認首輪取值、空窗、過期或既有設定共存，會擠壓發佈緩衝。 |
| 移除 Claude | 約 2–4 天。移除 `Sources/Revlimiter/AppModel.swift:55` provider、`Sources/UsageCore/Claude/ClaudeProvider.swift:17` 與相關驗證。調整 `Sources/UsageCore/Model.swift:3`、`Sources/UsageCore/Polling/SnapshotFile.swift:23` 的舊快照相容性，以及 `Sources/Revlimiter/PanelView.swift:36`、`Sources/Revlimiter/SettingsView.swift:43`、`Sources/Revlimiter/MenuBarLabel.swift:77`。含本機 Insights 時同步移除 `Sources/Revlimiter/InsightsModel.swift:24` 的預設來源、`Sources/UsageCore/Insights/InsightsModels.swift:5`、`Sources/UsageCore/Insights/InsightsScanner.swift:76` 的 Claude 來源及本地化字串 `Resources/zh-Hant.lproj/Localizable.strings:65`，更新相關 tests（如 `Tests/UsageCoreTests/SnapshotFileTests.swift:48`）。 | Claude 選單列額度及 Insights 歷史在 1.0.0 不提供。既有快照若含 Claude 項目，須保留 Codex／Gemini 快照和偏好，使用者的 Claude Code 桌面登入與原始工作紀錄應無須變動。 | 三案最低。將第三方 Claude 憑證、端點及本機掃描移出發佈版本，可消除這些功能所生的直接接觸。[S1][S2][S3] | 除額度和隱私說明 `README.md:42`、`README.md:132`、`README.md:139`、`README.zh-TW.md:42`、`README.zh-TW.md:132`、`README.zh-TW.md:139`，清除首頁、Insights、FAQ 的 Anthropic 整合宣稱（例如兩份 README 的第 7、122、142、182 行）。更新 `docs/launch/posts-en.md:10`、`docs/launch/posts-en.md:22`、`docs/launch/posts-en.md:34`、`docs/launch/posts-en.md:42`、`docs/launch/posts-zh-TW.md:7`、`docs/launch/repo-metadata.md:3`、`docs/launch/repo-metadata.md:4`、`docs/launch/repo-metadata.md:11`、`docs/launch/checklist.md:3`。在 `docs/research/2026-12-02-promotion-monetization.md:9`、`docs/research/2026-12-02-promotion-monetization.md:24`、`docs/research/2026-12-02-promotion-monetization.md:43` 補上 1.0.0 決策及歷史行為時點。 | 時程不依賴 Anthropic 回覆。T−7 確認範圍，預留舊快照升級及全新安裝的回歸驗證。 |

## 建議

**建議採用移除 Claude，作為 Revlimiter 1.0.0 的公開發佈方案。** 現況以第三方 App 直接讀取訂閱憑證並發出自動請求，缺少適用的只讀例外。替代方案 b 用的是文件化欄位，能提供部分原有體驗，但在首次使用 Claude Code 前不會提供新樣本，也沒有當前整合顯示的逐模型額度。先移除可以讓發佈不依賴授權回覆，並保留之後透過文件化介面恢復功能的選擇。[S1][S2][S4]

| 後續子任務 | 範圍與依賴 | 風險與檢查方向 |
| --- | --- | --- |
| 發佈版移除 Claude | 主線確認方案後移除 provider、限額 UI、Claude Insights 與舊資料入口，保留其他供應商舊資料的相容性。 | 混合供應商快照可能因舊 enum case 遺失而整包解碼失敗。用舊版含 Claude／Codex／Gemini 的快照走升級路徑，另測全新啟動、手動刷新、設定、Insights 及另一語系。確認 Claude Keychain 和用量端點沒有執行入口。 |
| 更新 1.0.0 文案 | 依賴主線確認發佈支援清單，與程式移除可並行準備，最後對照發佈版。涵蓋兩份 README、發佈清單、宣傳文、repo metadata 及 12-02 報告決策。 | 舊三工具標語、隱私／登入提示、topics 或發佈命令可能殘留。對照實際 build 的選單、設定與 Insights。 |
| 向 Anthropic 詢問 | 主線可使用同目錄的英文草稿。可與上兩項並行，回覆只作後續是否恢復的依據。 | 回覆若只確認一般訂閱計量或官方 CLI，無法作為目前 Keychain 取用的許可。核對來函權限、明確涵蓋的憑證／資料流、版本、方案、頻率、公開分發及條件。 |
| 評估恢復 statusline | 獨立於 1.0.0 的驗證工作，先定義能接受的方案、時效與資料範圍，再依官方回覆或文件評估是否發佈。 | 實測 2.1.334 與當前支援版、受支援帳號的第一個回應前後、各窗口缺席及到期，確認不覆蓋現有 statusline，且只存欄位白名單。若驗證只涵蓋不完整的方案或只有靜態資料，避免恢復即時限額宣稱。[S4][S5] |

## 詢問 Anthropic 的窗口

Claude Code 的認證說明把「特定使用方式可用哪種認證」導向官方 Contact sales。該頁目前把業務人工受理列為複雜部署用途，亦連到 Support Center。對獨立開源工具，建議從已登入的 Claude 帳號進入 **Get help → Send us a message**，請 Product Support 轉交能針對第三方認證提供書面回覆的團隊。官方說明人工轉介依方案及問題而異，回覆可在原支援對話查閱。若支援人員指定走 Contact sales，再沿官方頁面轉介。[S1][S27][S28]

## 附錄：本機唯讀證據

### A. JSONL 中繼資料抽樣

遞迴檢查非符號連結的 JSONL，每檔前 100 行。串流只取允許的時間、type、模型、usage 中繼資料並跳過對話值。受檢配額鍵名包括 `rate_limits`、`rateLimits`、`rateLimitInfo`、`five_hour`、`seven_day`、`resets_at`、`resetsAt`、`utilization`、`used_percentage`，檢查位置為根層、`message` 及 `message.usage`。以下為去識別化輸出。

```text
sample=first_100_rows_per_recursive_jsonl_file
files=850
rows_sampled=58469
unparsed_rows=0
unread_files=0
timestamp_rows=45989
assistant_rows=12921
model_rows=12921
usage_rows=12921
quota_field_rows=0
```

### B. PATH 預設 2.1.335，statusline 靜態檢查使用 2.1.334

PATH 預設為 2.1.335。另有既存 2.1.334 安裝，以下是兩版 `--version` 與從 2.1.334 二進位擷取的 statusline 節錄。五小時與七天物件均含 `used_percentage` 和 `resets_at`，程式以 `resets_at * 1000` 轉為毫秒比較。這次未啟動帶設定的互動 session；官方描述與靜態輸出一致，實際帳號取值待驗證。[S4][S5]

```text
2.1.335 (Claude Code)
2.1.334 (Claude Code)
...($t.five_hour||$t.seven_day||$t.spend_limit)&&{rate_limits:$t}
.rate_limits.five_hour.used_percentage
.rate_limits.seven_day.used_percentage
```

### C. /usage 實測與版本差異

2.1.334 的 `--help`、`usage --help`、`/usage --help` 都以 0 結束，顯示同一個頂層 usage，`Commands:` 沒列 `usage`。二進位內可見 `/usage` 註冊，這只證明指令定義存在。

```text
Usage: claude [options] [command] [prompt]
type:"local-jsx",name:"usage"
type:"local",name:"usage",aliases:["cost","stats"],supportsNonInteractive:!0
```

2026-12-03 主線用 PATH 預設版 `2.1.335 (Claude Code)` 執行 `claude -p "/usage"`，rc=0，輸出 25 行。除了下列結構，輸出也列出 Top skills／subagents／plugins／MCP servers 占比。以下節錄已去識別化。

```text
What's contributing to your usage?
Last 24h · <N> requests · <N> sessions
Last 7d · …
82%  Start fresh when you switch tasks · run /clear
grep -niE 'reset|limit|week|5-hour|session.*%|used' → rc=1，無命中
```

這次 print mode 輸出沒有五小時／週上限百分比或重置時間。互動 `/usage` 的 PTY 擷取仍未驗證。

## 來源

- [S1] Anthropic，Claude Code Legal and compliance — https://code.claude.com/docs/en/legal-and-compliance （查詢 2026-12-03）
- [S2] Anthropic，Consumer Terms of Service — https://www.anthropic.com/legal/consumer-terms （查詢 2026-12-03）
- [S3] Anthropic，Usage Policy — https://www.anthropic.com/legal/aup （查詢 2026-12-03）
- [S4] Anthropic，Customize your status line，Available data — https://code.claude.com/docs/en/statusline#available-data （查詢 2026-12-03）
- [S5] Anthropic，Claude Code changelog，v2.1.80 — https://code.claude.com/docs/en/changelog#2-1-80 （查詢 2026-12-03）
- [S6] Anthropic，Claude Code Commands — https://code.claude.com/docs/en/commands （查詢 2026-12-03）
- [S7] Anthropic，Monitoring Claude Code — https://code.claude.com/docs/en/monitoring-usage （查詢 2026-12-03）
- [S8] Anthropic，Hooks reference — https://code.claude.com/docs/en/hooks （查詢 2026-12-03）
- [S9] Anthropic，Usage and Cost Analytics API — https://platform.claude.com/docs/en/manage-claude/usage-cost-analytics-api （查詢 2026-12-03）
- [S10] Anthropic，Claude Code CLI reference — https://code.claude.com/docs/en/cli-reference （查詢 2026-12-03）
- [S11] Anthropic，Commercial Terms of Service — https://www.anthropic.com/legal/commercial-terms （查詢 2026-12-03）
- [S12] VentureBeat，Anthropic 對媒體說明及報導（二手） — https://venturebeat.com/technology/anthropic-cracks-down-on-unauthorized-claude-usage-by-third-party-harnesses （查詢 2026-12-03）
- [S13] OpenCode issue #7410，使用者回報（二手） — https://github.com/anomalyco/opencode/issues/7410 （查詢 2026-12-03）
- [S14] OpenCode，anthropic legal requests，合併 commit — https://github.com/anomalyco/opencode/commit/1ac1a02 （查詢 2026-12-03）
- [S15] OpenCode，PR #18186（未能開啟，HTTP 狀態未知，以 [S14] 代替） — https://github.com/anomalyco/opencode/pull/18186 （查詢 2026-12-03）
- [S16] OpenCode，v2.2.3 release — https://github.com/anomalyco/opencode/releases/tag/v2.2.3 （查詢 2026-12-03）
- [S17] OpenCode，Claude Agent provider design — https://github.com/anomalyco/opencode/blob/dev/specs/v2/claude-agent-provider.md#login （查詢 2026-12-03）
- [S18] Anthropic，Use the Claude Agent SDK with your Claude plan — https://support.claude.com/en/articles/15036540-use-the-claude-agent-sdk-with-your-claude-plan （查詢 2026-12-03）
- [S19] Claude Code issue #21943，第三方維護者的用量介面提案及社群回覆（二手，無官方授權答覆） — https://github.com/anthropics/claude-code/issues/21943 （查詢 2026-12-03）
- [S20] CodexBar，v0.85.0 Claude provider — https://github.com/steipete/CodexBar/blob/v0.85.0/docs/claude.md （查詢 2026-12-03）
- [S21] CodexBar，v0.85.0 release — https://github.com/steipete/CodexBar/releases/tag/v0.85.0 （查詢 2026-12-03）
- [S22] CodexBar，Keychain 提示修正 PR #5082 — https://github.com/steipete/CodexBar/pull/5082 （查詢 2026-12-03）
- [S23] QuotaBar，README，Privacy and credentials — https://github.com/mcmakdonal/QuotaBar#privacy-and-credentials （查詢 2026-12-03）
- [S24] Clawd on Desk，Setup guide，Claude Code usage — https://github.com/rullerzhou-afk/clawd-on-desk/blob/main/docs/guides/setup-guide.md#claude-code-usage-official-status-line-not-scraping （查詢 2026-12-03）
- [S25] Anthropic，Usage and Cost API（舊版） — https://platform.claude.com/docs/en/manage-claude/usage-cost-api （查詢 2026-12-03）
- [S26] Anthropic，Usage limit best practices，Monitor your consumption in Usage settings — https://support.claude.com/en/articles/9797557-usage-limit-best-practices （查詢 2026-12-03）
- [S27] Anthropic，Contact sales — https://claude.com/contact-sales （查詢 2026-12-03）
- [S28] Anthropic，How to get support — https://support.claude.com/en/articles/9015913-how-to-get-support （查詢 2026-12-03）
- [S29] Claude Code issue #67754，官方 repo 協作者 2026-08-17 回覆 — https://github.com/anthropics/claude-code/issues/67754 （查詢 2026-12-03）
- [S30] Claude Usage Bar，README 版本紀錄與測試版本 — https://github.com/d-mato/claude-usage-bar#version-history （查詢 2026-12-03）
