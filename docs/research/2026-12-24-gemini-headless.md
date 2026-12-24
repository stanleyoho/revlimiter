# Antigravity 關閉時取得 Revlimiter 的 Gemini 額度

## 非法律意見

查證日期為 2026-12-24，Revlimiter 程式以 `f8ff8e2` 為準。這是發佈決策用的技術與公開條款查證。企業帳號還可能適用管理員接受或簽署的條款。[S1]

## 結論與建議

**可以不開 Antigravity IDE 視窗。首選是原版 Antigravity CLI 的 `agy usage --json`。** Google 自 CLI v1.5.22 起文件化這個非互動指令，會輸出模型群組、限額、剩餘百分比或數量與重置時間。官方 Plans 的 Check your usage and quota 章節把 Desktop、Web、CLI 和 Mobile 列為查詢 Antigravity 額度的途徑。[S4]適用帳號可看到 Gemini 五小時及每週限額。實際登入後的 JSON 欄位、方案標籤、模型分組與 IDE 數值是否一致，仍待同帳號同時比對。[S3][S4]

若要接到 Revlimiter，先驗證同一帳號下兩個來源的 Gemini 群組、單位、剩餘量與重置時間，並確認無桌面視窗、查詢耗時、CPU 峰值、自動更新行程、15 分鐘檢查間隔、設定寫入、日誌累積與清理及退出後無殘留。由使用者自行完成官方 CLI 登入，Revlimiter 只執行固定的查詢指令並擷取額度欄位。未安裝、未登入、無該類額度或查詢失敗時應顯示原因與上次更新時間。公開條款允許透過受支援介面執行未修改的 Antigravity harness，定期輪詢的頻率與第三方發佈情境如需明確依據，宜向 Google 確認。[S1][S3]

現行 Revlimiter 只找到 `language_server`／`language_server_*` 行程，從候選 argv 或環境取得本機 CSRF 權杖，用 `lsof` 找出 loopback 監聽埠再呼叫 `https://127.0.0.1:<port>/exa.language_server_pb.LanguageServerService/GetUserStatus`。主線快照顯示此來源停在 2026-12-21 02:59:45 UTC。該 RPC 在已查公開文件中沒有合約。本次查證的條款明列禁止在官方 runtime 外的第三方軟體直接使用 Antigravity 憑證，補足 12-02 研究未引用的部分。[S1][S10]

## 取得方式

### a. 短暫執行 Antigravity CLI，或啟動其 language server

**可行性：** 原版 `agy usage --json` 是 Google 文件化供腳本使用的獨立命令。官方指出它與 `agy -p "/usage"` 的輸出相同，headless 文件也說明 `/usage` 由 CLI 內部處理。應選用專門的 `usage` 子指令，不提交模型 prompt。文件支援 `text`、`json`、`stream-json`，未在該頁承諾 JSON schema 版本及帳號方案標籤。以 Gemini API key 登入時，該指令不適用。部分 Google Cloud／Gemini Enterprise 帳號沒有逐模型配額條。[S3][S4][S5]

官方自訂 status line 的 JSON 在 `quota` 提供 `remaining_fraction` 或 `remaining_amount`、`reset_time` 與 `reset_in_seconds`。此案不採用，因需開啟互動式工作階段並修改 CLI 設定。[Antigravity CLI status line](https://antigravity.google/docs/cli/statusline/#custom-status-line-scripting)

**已實測：** 以隔離家目錄和 macOS 沙箱執行本機 `agy --help`、所列子指令的 `agy help <subcommand>`，另執行 `agy usage --help`、`agy server --help` 與 `agy agentapi --help`。根說明列出 `acp`、`agent`／`agents`、`agentview`、`changelog`、`conversations`、`help`、`install`、`login`、`logout`、`mcp`、`mic-serve`、`models`、`plugin`／`plugins`、`remote-control`、`server`、`update`、`usage`。其中 `agy help help` 回報指令無法辨識，`agy help update` 印出用途後回傳 2。根旗標 `--no-server` 指內嵌 language server，`--server` 指連到正在運行的共享 CLI server，`--hub` 指提供本機 Web UI。也檢查了 `agy server` 的五個子指令說明。第一次用全面禁止網路的沙箱執行 `agy usage --json`，會在綁定 `127.0.0.1` 時失敗。改用僅允許 localhost 並隔離真實家目錄的沙箱後，指令回傳 1，輸出如下。隔離家目錄的 `cli.log` 記錄 `Language server version: 1.6.3`。每次實測前後的 `pgrep -fl agy` 比對都未發現新增行程。登入成功後的 JSON 與 IDE 配額數值未驗證。

```text
Error: Please sign in to view account usage. Launch the CLI without arguments to sign in.
```

**自行啟動 server：** `agy server` 自 v1.6.0 起有 `start`、`status`、`stop`、`restart`、`run`，主用途是讓 CLI 對話跨 session 存續。主線既有 CLI 日誌曾記錄 agy 在本機短暫開 HTTP 監聽、未登入、隨即關閉。從已查說明沒有找到可對外依賴的 `GetUserStatus` 契約、CLI server 的 CSRF 取得介面，或其回應與 IDE 一致的承諾。本機實測中，CLI server 寫入 hub discovery 檔 `~/.gemini/antigravity-cli/daemon/cli_<pid>.json`。`pid`、`httpsPort`、`httpPort` 為整數，`lsVersion`、`csrfToken`、`subclientType` 為字串。此檔未文件化，隨時可能變，且 `GetUserStatus` 在 CLI server 是否可用仍未驗證，因此不採用。`sharedServer` 在官方 CLI reference 列的預設值為 `"off"`，`"auto-start"` 的原文為 “attach to a running server, or start one in the background when inactive”。文件描述的是本機互動工作階段，`agy usage` 是否受此設定影響未驗證。[S5] 安裝在 CLI 目錄下的 `agentapi` 只是轉呼叫 `agy agentapi` 的 shell 包裝。該說明列出 `get-conversation-metadata`、`new-conversation`、`send-message`，未列額度命令。另外，文件化的 `agy acp` 是不同介面，連上後可在支援的編輯器手動查額度，見 d。[S3][S5][S6]

**權限、邊界和影響：** 使用普通 macOS 帳號及已安裝、已正常登入的 CLI 即可走文件化流程。CLI 自己處理其登入資料和向 Google 查詢，Revlimiter 不需接觸 CLI 憑證檔或 IDE 的 CSRF。IDE 未安裝、沒開或未登入時，仍可使用已獨立安裝且登入的 CLI。CLI 未安裝無法執行，未登入無法取得帳號配額，IDE 的登入不可當成已驗證的 CLI 登入。這是非互動 shell 指令，無須顯示 IDE 或啟動 Dock App。登入狀態下的耗時、CPU、記憶體與後端流量未量測。若直接啟動共享 server，另有常駐資源與影響既有 CLI 工作階段的風險，不能為清理測試而停止使用者正在用的 server。`sharedServer` 的設定及其適用範圍見上段。[S3][S5]

**已實測的啟動副作用：** 在全新隔離家目錄執行 `agy usage --json` 時，CLI 寫入 installation UUID，在 `config.json` 初始化 plugin 設定，並觸發自動更新檢查。本次自動更新因 `~/.local/bin` 不可寫而記錄 `skipping update`。正常環境的 agy 執行日誌中，`Spawned background update process` 合計 143 筆，並記錄 15 分鐘的快速路徑。推論正常環境執行 `usage` 可能啟動更新行程，實際是否會啟動未驗證，既有家目錄是否再次寫入也未驗證。隔離家目錄兩次執行 `agy usage --json`，每次各新增一個日誌檔（`log/cli-20261224_115831.log`、`log/cli-20261224_115925.log`）。本機 `~/.gemini/antigravity-cli/log` 複審快照約有 896 項，`cli.log` 指向最新一檔。CLI 是否自動清理未驗證。官方疑難排解的停用方式原文為 “Set the AGY_CLI_DISABLE_AUTO_UPDATE environment variable to true inside your shell profile”，本次未實測此設定。推論從 Finder 或登入項目啟動的 GUI App 通常不會讀取 `~/.zshrc`，本次未實測。產品需驗證自行設定子行程的 `AGY_CLI_DISABLE_AUTO_UPDATE=true`，以及以絕對路徑尋找並啟動 agy。[Antigravity CLI troubleshooting](https://antigravity.google/docs/cli/troubleshooting/#resolve-self-updater-locks-and-failures)

**同時開著 IDE 和 CLI：** 系統可能同時有 IDE language server 與 CLI 內嵌或共享 server。現行 scanner 先以執行檔名過濾，主線所見的 agy 內嵌 server 由 `agy` 行程承載，會被排除。若日後實際冒出兩個符合名稱的行程，依序取 Antigravity App 路徑且有 argv token、同 App 路徑的 hub、同 App 路徑的其他候選、非 App 路徑且有 argv token。同層取第一筆，選定 PID 後只試它的埠。若產品採用 CLI 路徑，來源應由設定明確選擇，對齊後才允許回退，避免把兩個帳號的數值合併。[S10]

### b. 借用本機 OAuth 憑證直接查 Google

**可行性：** 不採用。已查的 Antigravity CLI、SDK 與 Cloud Quotas 公開文件沒有提供以這些內部 OAuth 憑證供第三方查詢 Antigravity 訂閱額度的正式端點。現行 `GetUserStatus` 是本機 RPC，不能據此認定有同名、同資料或同授權的公開 Google API。內部端點未文件化，隨時可能變。Antigravity 補充條款明文禁止在官方 runtime 外直接於第三方軟體使用該服務配發的 OAuth 憑證。[S1][S3][S9][S12]

**已實測靜態檢查，外部呼叫未驗證：** `~/.gemini/antigravity-cli/antigravity-oauth-token` 是 JSON 物件，頂層有 `token`、`auth_method`、`id_token_email` 與 `writer_id`。下層 `token` 有字串 `access_token`、`token_type`、`refresh_token`、`expiry` 和整數 `expires_in`。`~/.gemini/google_accounts.json` 有字串 `active` 與陣列 `old`，頂層未見 access／refresh token 欄位。僅核對欄位名與型別，未輸出任何值，也未用檔案內容呼叫任何服務。檔案存在不足以判斷登入是否有效。

**權限、邊界和影響：** 假設使用此案，需要讀取本機同使用者的祕密檔和可用 Google 身分憑證，會向 loopback 外傳送認證資料。即使不需 UI 或已安裝 IDE，檔案缺失、憑證失效或權限不合時都不能依賴，且刷新是否影響原生登入未驗證。IDE 或 agy 未登入時不可把殘留檔案當成授權。無視窗與 Dock 需求屬推估，未量測 CPU，也未嘗試刷新或更動設定。

### c. Antigravity IDE 隱藏常駐

**可行性：** 適合願意維持已登入 IDE 在背景運行的使用者。可手動執行 `open -g -j -a Antigravity`，或把 App 加入 macOS 登入項目；登入項目需要改系統設定，且要另檢查版本與登入流程是否可安靜啟動。依 macOS `man open`，`-g` 讓 App 不切到前景，`-j` 以隱藏方式啟動。Revlimiter 讀取方式仍取決於 IDE 是否啟動適用的 language server 和有效登入。

**已實測靜態與基線，啟動後未驗證：** 本機 Antigravity 2.43.0 桌面 App 安裝體積為 `514M`（`du -sh`），`pgrep -x Antigravity` 回傳 1，App 的 Info.plist 沒有 `LSUIElement` 或 `LSBackgroundOnly` 設定。這是安裝體積及關閉態基線。因 `open` 經 LaunchServices 啟動，無法在本次驗收保證原生 App 不會讀既有登入並連外，因此未執行；隱藏後的視窗、Dock 圖示、閒置 CPU／RSS、喚醒行為及額度刷新皆未量測。預期 `-j` 隱藏視窗，但一般桌面 App 的 Dock 圖示仍可能存在。將來若以獲授權測試帳號量測，可對照關閉態、冷啟動及隱藏閒置時的主行程與 helper 合計 CPU／RSS、Dock、login prompt 和額度更新時間。

**權限、邊界和影響：** 需要已安裝 IDE 及有效的 IDE 登入，agy 是否已登入無關。IDE 不存在時無法啟動，未登入時可能顯示登入提示或有服務卻無帳號額度，視窗隱藏也不能保證不會跳出提示。Revlimiter 這段呼叫只至 `127.0.0.1`，Antigravity 原生背景服務可連 Google。Revlimiter 仍需同使用者的行程參數、目標 PID 環境和 `lsof`；它不需要讀取 OAuth 檔。現行本機 RPC 與 CSRF 的第三方依賴仍待釐清，見條款。[S1][S10]

### d. 其他官方或文件化途徑

**可行性：** Antigravity 自己的 Web、Mobile 和 ACP 能提供同產品的手動查詢途徑。其餘介面依產品或專案計量。以下五項均未以登入帳號實測，CPU 未量測。[S3][S4][S7][S9]

| 途徑 | 做法、憑證與使用者影響 |
| --- | --- |
| Antigravity Web／Mobile | 到官方產品的 Settings → Usage 查看模型群組額度與重置時間。Web 需要瀏覽器及 Antigravity 登入，Mobile 需要 App 及其登入，兩者均需由官方客戶端連外。未安裝桌面 IDE 或 agy 仍可手動查。未登入需完成該客戶端的登入。會開瀏覽器視窗或手機 App。未找到第三方資料匯出的公開介面。 |
| Antigravity ACP `/usage` | 在官方列出的 ACP 編輯器連上已登入的 Antigravity ACP 後手動輸入裸 `/usage`，可在不跑模型 turn 的情況查看帳號額度與 session token。需要支援的編輯器，未安裝或未登入桌面 IDE 不影響，仍需安裝並登入 Antigravity CLI／ACP。會有編輯器視窗與可能的 Dock 圖示。官方未承諾該 slash command 可當獨立的第三方 quota API。 |
| Gemini CLI `/stats model` | 由使用者在原版 Gemini CLI 的終端工作階段查看用量、請求數和其配額資訊，登入依 Gemini CLI 的認證方式，可能連 Google。Antigravity IDE 或 agy 的安裝與登入無法替代 Gemini CLI 所需的身分。所查 Gemini CLI 文件將數字歸於自己的用量與限額，未證實是 Antigravity 五小時或每週額度。 |
| Google AI Studio | 可登入瀏覽器查看 Gemini API key 所在專案的用量、費用與速率配額。Antigravity 官方清楚區分 API key 與 Antigravity 方案配額，並把 API key 使用者導向 AI Studio。無須桌面 IDE 或 agy，需 Google 登入及適用專案權限，會開瀏覽器視窗及連 Google。 |
| Google Cloud Quotas API | Google 公開原始碼提供依 project、folder 或 organization 以及 service 列出或讀取 `QuotaInfo` 的 RPC 與 REST 綁定。走 API 可無視窗，需 Cloud 授權身分及資源的讀取權限，會向 Cloud 服務連外。IDE 或 agy 未安裝、未登入或關閉均不影響其 Cloud 認證。未找到此 API 提供 Antigravity 個人五小時或每週消耗。 |

## 條款原文

### Antigravity 補充條款

Google 在同一段列出禁止的行為及允許的整合方式。[S1]

> Do not abuse, harm, interfere with, or disrupt the Service. This includes, but is not limited to: (a) using entitlements or credentials (such as OAuth tokens) provided by the Antigravity service directly within third-party software, tools, or services outside the official Antigravity runtime; (b) modifying or bypassing the Antigravity runtime, or repurposing the Antigravity harness to act as a raw model proxy for an external agent loop or inference backend; or (c) sharing, pooling, or reselling individual entitlements across multiple users.
>
> However, running the unmodified Antigravity harness through its supported interfaces—such as wrapping it with a third-party user interface (e.g., via agent client protocol), calling it as a tool or subagent from another harness, using the Antigravity CLI in headless mode, or configuring it through supported customization and extension mechanisms (such as custom agents, MCP servers, skills, rules, hooks, plugins, or supported prompt extensions)—is permitted.

依 (a)，b 的「直接重用 OAuth 憑證查額度」有明文限制，未見只讀例外。條文對僅在本機檢視檔案格式的研究沒有單獨規定。[S1]

a 的 `agy usage --json` 有官方腳本文件，屬於應評估的受支援介面。條文未單獨明文說明 Revlimiter 的定時喚起頻率或具體發佈方式。a／c 若擷取程序 CSRF 之後自行呼叫未文件化的本機 RPC，條文未明文說該 CSRF 是否屬於「官方 runtime 外直接使用憑證」，也未明文說明 (b) 是否適用於自行呼叫該內部 RPC。條文未列該 RPC 為受支援介面。c 的隱藏啟動及登入項目本身未明文，不能從其 macOS 行為推定額度介接獲允許。[S1][S3]

### Google 通用條款

“Don’t abuse our services” 的禁止行為包括下列節錄。相鄰條目也限制違反網頁機器可讀指示的自動存取、為提取商業秘密或專有資訊而進行的逆向工程（適用法律允許時例外）。本段未明文核准或禁止第三方以官方 CLI 讀 Antigravity 額度、隱藏啟動 IDE 或讀本機 CSRF，仍須同時看 Antigravity 補充條款。[S2]

> spamming, hacking, or bypassing our systems or protective measures

### Gemini API／Google APIs

Google APIs Terms of Service §2(c) 對適用的 API 規定如下，§2(d) 另要求不得規避文件所述限額。此條款可用於判斷 d 中適用的 Google API 路徑，不能當成使用 Antigravity OAuth 呼叫未文件化端點的依據。[S8]

> You will only access (or attempt to access) an API by the means described in the documentation of that API.

Gemini API Additional Terms 原網址回傳 HTTP 301，轉往當次研究允許清單以外的網域，**未能取得**內容及核對其原文。Antigravity 官方文件將原生 Gemini API key 用量列在 Gemini Developer API 計費下；本次未使用 API key。若日後加做 AI Studio／Gemini API 用量整合，需先獨立核對該服務條款。[S4][S11]

## 隱私與安全

| 方式 | Revlimiter 或研究會讀取 | 127.0.0.1 以外的傳輸 | 登入及設定 |
| --- | --- | --- | --- |
| a. 官方 `agy usage --json` | 建議只讀 CLI 的 stdout 額度欄位與 exit status。CLI 會使用自己的環境與登入狀態。 | 研究隔離執行只許 loopback。實際登入查詢由官方 CLI 與後端服務連線。Antigravity 條款原文為 “When you use the Service, we record and store your user data, interaction data pertaining to your usage of the Service, related metadata connected to the Service”，並把收集時間限定為 “when you have the Service running”。推論定時喚起會增加服務運行次數，實際傳輸內容未驗證。[S1] | 首次登入由使用者自行完成，登入後的憑證刷新或快取寫入未驗證。全新隔離家目錄實測寫入 installation UUID、在 `config.json` 初始化 plugin 設定並觸發自動更新檢查，因 `~/.local/bin` 不可寫而記錄 `skipping update`。正常環境的日誌合計有 143 筆 `Spawned background update process`，另有 15 分鐘快速路徑。推論正常環境的 `usage` 可能啟動更新行程，實際是否啟動及既有家目錄是否再寫入均未驗證。隔離家目錄兩次執行 `agy usage --json`，每次各新增一個日誌檔（`log/cli-20261224_115831.log`、`log/cli-20261224_115925.log`）。本機 `~/.gemini/antigravity-cli/log` 複審快照約有 896 項，`cli.log` 指向最新一檔。CLI 是否自動清理未驗證。 |
| a. 自行控制 server／RPC | CLI server 實測寫入 `~/.gemini/antigravity-cli/daemon/cli_<pid>.json`。其中 `pid`、`httpsPort`、`httpPort` 為整數，`lsVersion`、`csrfToken`、`subclientType` 為字串。檔案未文件化，隨時可能變，不採用。CLI server 是否支援 `GetUserStatus` 未驗證。 | 即使 RPC 本身走 loopback，原生 server 仍可能連後端。 | 共享 server 的啟停可能打斷其他 CLI 工作。未使用真實登入試驗。 |
| b. 直接 OAuth | 會觸及 access、refresh token 與帳號識別欄位；研究僅檢查 schema。 | 假設採用會把憑證送到外部 API，本次沒有送。 | 只讀檔不需改設定。刷新、註銷或服務端狀態變化未驗證。 |
| c. 隱藏 IDE | Revlimiter 會讀行程參數、必要時讀選定 PID 的環境，並用 `lsof` 判斷 loopback 埠。 | Revlimiter 的 RPC 走 loopback。IDE 原生服務可自行對外同步或傳送服務資料。 | 手動隱藏啟動不等於調整登入項目。設定開機常駐需使用者修改 macOS 設定。既有登入、更新與提示的運行期行為未實測。 |
| d. 官方替代方式 | 官方 Web、Mobile、ACP、Gemini CLI 與 AI Studio 由各自的客戶端處理登入。Cloud API 需相應 Cloud 憑證。 | 使用各自的 Google 服務。研究僅未登入讀取公開文件。 | 可能需獨立登入或 Cloud 授權。手動查看無 Revlimiter 設定變更，也不會建立跨產品帳號對應。 |

## 來源

下列公開來源於 2026-12-24 以無憑證 HTTP GET 核對。未取得的頁面保留最初 URL 和 HTTP 狀態，未跟隨超出允許清單的轉址。

- Antigravity Additional Terms（HTTP 200）。[S1][S1]
- Google Terms of Service（HTTP 200）。[S2][S2]
- Antigravity CLI Model quotas。文件原文 “For scripts, add --json or --output-format (text, json, or stream-json)”（HTTP 200）。[S3][S3]
- Antigravity Plans，Check your usage and quota。文件原文 “Monitor your remaining model quota, reset countdowns, and AI credit balance from whichever surface you use”（HTTP 200）。[S4][S4]
- Antigravity CLI reference 與 Headless mode（HTTP 200）。[S5][S5]、[Headless mode](https://antigravity.google/docs/cli/headless/)
- Antigravity CLI 自訂 status line（HTTP 200）。[Custom status line scripting](https://antigravity.google/docs/cli/statusline/#custom-status-line-scripting)
- Antigravity CLI 更新疑難排解（HTTP 200）。[Resolve self-updater locks and failures](https://antigravity.google/docs/cli/troubleshooting/#resolve-self-updater-locks-and-failures)
- Antigravity ACP。另以本機 `agy agentapi --help` 複核該子指令是不同介面（HTTP 200）。[S6][S6]
- Google Gemini CLI 的 quota and pricing 文件（HTTP 200）。[S7][S7]、[Gemini CLI commands](https://github.com/google-gemini/gemini-cli/blob/main/docs/reference/commands.md)
- Google APIs Terms of Service（HTTP 200）。[S8][S8]
- Google 官方 Cloud Quotas v1 protobuf（HTTP 200）。Cloud Quotas REST 文件與 Vertex AI 的配額說明原頁未能取得，皆回傳 HTTP 301 至允許清單以外的 `docs.cloud.google.com`。[S9][S9]、[Cloud Quotas REST](https://cloud.google.com/docs/quotas/reference/rest)、[Vertex AI quotas](https://cloud.google.com/vertex-ai/generative-ai/docs/quotas)
- Revlimiter 基準程式及 README，另參考 2026-12-02 研究及本案主線快照。[S10][S10]、[Provider](../../Sources/UsageCore/Antigravity/AntigravityProvider.swift)、[README](../../README.md)、[2026-12-02 條款背景](2026-12-02-promotion-monetization.md)
- Gemini API Additional Terms 與 Gemini API rate limits 未能取得，兩者原頁回傳 HTTP 301 至允許清單以外的 `aistudio.google.com`。Google AI Studio 的登入介面未查詢。[S11][S11]、[Gemini API rate limits](https://ai.google.dev/gemini-api/docs/rate-limits)
- Antigravity SDK Reference（HTTP 200）。[S12][S12]

[S1]: https://antigravity.google/terms/
[S2]: https://policies.google.com/terms?hl=en
[S3]: https://antigravity.google/docs/cli/commands/usage/
[S4]: https://antigravity.google/docs/plans/
[S5]: https://antigravity.google/docs/cli/reference/
[S6]: https://antigravity.google/docs/cli/acp/
[S7]: https://github.com/google-gemini/gemini-cli/blob/main/docs/resources/quota-and-pricing.md
[S8]: https://developers.google.com/terms
[S9]: https://github.com/googleapis/googleapis/blob/master/google/api/cloudquotas/v1/cloudquotas.proto
[S10]: ../../Sources/UsageCore/Antigravity/AntigravityParsers.swift
[S11]: https://ai.google.dev/gemini-api/terms
[S12]: https://antigravity.google/docs/sdk/reference/
