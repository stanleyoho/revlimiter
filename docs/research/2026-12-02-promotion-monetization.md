# Revlimiter 1.0.0 推廣與變現研究

## 結論摘要

- 先在 Show HN 發佈可試用的版本，隔天用 Threads 和 X 分別觸及台灣開發者及英文受眾。再視版規發 r/SideProject，最後排免費 Product Hunt；見「推廣管道」和「發佈時程」。[S18][S20][S21][S22][S23]
- T−7 先決定哪些上游整合能隨版啟用，T0 才公開連結；首月優先修安裝阻塞，至少每週備份 GitHub 流量。維持 1.0.0 免費、ad-hoc 簽署、不公證，Homebrew 由獨立的自建 tap 工作交付；見「發佈時程」和「成效追蹤」。[S1][S2][S27]
- 贊助優先查核 Ko-fi 接台灣 PayPal 商業帳戶的資格；Ko-fi 台灣地區支援未驗證，確認前先不掛連結。GitHub Sponsors 目前支援的地區清單未列台灣；見「贊助平台」。[S30][S31][S32][S33]
- 建議累積 300 次 DMG 下載、100 星，且有 5 位不同使用者明確表達對同一候選功能的付費意願，才開始評估 Pro；這些是主觀門檻，見「Pro 觸發條件」。下載數不等於人數。[S26][S28]
- **決策前分析。** 最大風險是 Anthropic 明文禁止第三方開發者代使用者以 Free、Pro、Max 或 Ultra 方案憑證送出請求，與 Revlimiter 目前使用 Claude Code 登入憑證讀取用量的路徑直接衝突。T−7 前決定 Claude Code 整合是否隨版啟用；若停用，從所有草稿與 `repo-metadata.md` 移除 Claude Code（含描述、topics 和指令），見「上游服務條款風險」。[S1][S45] 2026-12-03 決定 1.0.0 移除 Claude Code 用量上限，洞察保留本機 Claude Code 紀錄。[決策來源](2026-12-03-claude-terms.md)

## 競品比較

星數是 2026-12-02 查詢時 GitHub 頁面顯示值，可能有快取及四捨五入。日期採該查詢時看到的最新穩定 release，查不到時註明。服務欄按 README 所列重點整理。分發欄依序列公證、App Store、Homebrew；未見證據以「未驗證」記錄。

| 名稱與網址 | GitHub 星數（2026-12-02） | 最近 release 或 commit（查詢 2026-12-02） | 支援的服務 | 授權／價格 | 公證／App Store／Homebrew | 資料來源 |
| --- | --- | --- | --- | --- | --- | --- |
| [CodexBar](https://github.com/steipete/CodexBar) | 約 23.5k | 2026-11-21，v0.85.0 | Claude、Codex、Antigravity；另有多個 provider | MIT／免費開源 | 未驗證／未驗證／有，專案 tap | [S3][S4][S5] |
| [UsageBar · kubilayege](https://github.com/kubilayege/UsageBar) | 2 | 2026-11-26，v1.7.7 | Claude Code、Codex、Cursor、OpenCode；Gemini CLI、Antigravity 為實驗支援 | 授權及價格未驗證 | 未公證／未驗證／未驗證 | [S6][S7] |
| [usagebar · vineellabs](https://github.com/vineellabs/usagebar) | 1 | 2026-07-19，commit `dc71f4d` | Codex、Claude | 授權及價格未驗證 | ad-hoc 簽署，公證未驗證／未上架（README）／Homebrew 未驗證，README 指定從原始碼安裝 | [S8][S54] |
| [UsageBar · idark7](https://github.com/idark7/UsageBar) | 0 | 2026-09-21，v3.0.1 | Claude Code、Codex | MIT／免費開源 | 未公證，見 README／未驗證／有，專案 tap | [S9][S10] |
| [UsageBar · abdelrahmanmagdii](https://github.com/abdelrahmanmagdii/usage-tracker) | 9 | 2026-11-22，v0.2.6 | Codex、Claude Code、Cursor、OpenCode、Devin、Antigravity、Gemini CLI | MIT／免費開源 | 有，見 README 及 release／未上架（README）／有，見 README | [S11][S12] |
| [QuotaBar](https://github.com/QuotaBar/QuotaBar) | 48 | 2026-11-29，v0.6.8 | Claude、Codex、Gemini、Cursor、Grok、Antigravity 等 | MIT／免費開源 | 有，見 README／未上架（README）／有，gentpan tap | [S48][S49] |
| [AgentLimits](https://github.com/Nihondo/AgentLimits) | 73 | 2026-10-31，v1.3.2 | Codex、Claude Code、GitHub Copilot；另有自訂服務 | MIT／免費開源 | 未驗證／未驗證／未驗證 | [S50][S51] |
| [Revlimiter](https://github.com/stanleyoho/revlimiter) | 未公開，星數未驗證 | 1.0.0 在 CHANGELOG 為 Unreleased；公開 release 日期未驗證 | 決策前：Claude Code、Codex、Gemini（透過 Antigravity）。2026-12-03 決定 1.0.0 移除 Claude Code 用量上限，洞察保留本機 Claude Code 紀錄。[決策來源](2026-12-03-claude-terms.md) | MIT／1.0.0 免費 | 未公證／此次以 GitHub 分發／自建 tap 另案，未驗證可安裝 | [S1][S2] |

- **定位為三個特定工具的用量面板。** CodexBar README 與 provider 文件也列出 Antigravity，kubilayege 的 README 也寫有實驗支援；abdelrahmanmagdii 的 UsageBar 同樣支援 Antigravity，且具公證與 Homebrew 安裝，是直接競爭對手。QuotaBar 也列有 Antigravity、公證與 Homebrew；AgentLimits 則以 macOS 小工具呈現 Codex、Claude Code 和 Copilot 用量。[S48][S50] idark7 和 vineellabs README 的產品主軸是 Claude 和 Codex，Revlimiter 則明確把透過 Antigravity 取得的 Gemini 用量列為第三項。[S1][S3][S5][S6][S8][S9][S11][S12]
- **示範選擇性啟用 Insights 和中文安裝流程。** Revlimiter 的 README 記載 Insights 預設關閉，啟用後才掃描本機日誌，另有繁中 README。CodexBar README 也描述 Agent Sessions 的資料控制；不宜以「只有 Revlimiter 提供本機隱私設定」宣傳。未逐一確認其他產品是否有同等的洞察功能或繁中流程。[S1][S3][S13]

## 上游服務條款風險

以下是產品與發佈風險評估，**非法律意見**。引文是官方條款節錄；適用約定須依實際帳戶、方案、地區及讀取方式確認。[S14][S15][S16][S17]

**Anthropic：Claude 消費者條款與 Claude Code 說明**（https://www.anthropic.com/legal/consumer-terms ；https://code.claude.com/docs/en/legal-and-compliance ）[S14][S45]

> Anthropic does not permit third-party developers to offer Claude.ai login into their own applications, or to route requests through Free, Pro, Max, or Ultra plan credentials on behalf of their users. Moreover, developers may not collect, store, or intermediate Claude.ai credentials or session tokens

[S45]

> Except when you are accessing our Services via an Anthropic API Key or where we otherwise explicitly permit it, to access the Services through automated or non-human means, whether through a bot, script, or otherwise.

[S14]

**決策前分析。** 消費者條款限制未明確允許的自動存取；Claude Code 文件另說 OAuth 供 Claude Code 與 Anthropic 原生程式的正常使用。README 所載整合從本機 Keychain 讀取 Claude Code 登入資料後呼叫用量端點，與上述限制直接相關。除非取得明確書面許可或改用允許的來源，建議停用該路徑。[S1][S14][S45] 2026-12-03 決定 1.0.0 移除 Claude Code 用量上限，洞察保留本機 Claude Code 紀錄。[決策來源](2026-12-03-claude-terms.md)

**OpenAI：Terms of Use**（https://openai.com/policies/terms-of-use/ ）[S15]

> Automatically or programmatically extract data or Output (defined below).

README 所載方式會透過 Codex CLI 登入資料讀取 ChatGPT 用量端點；條文提到 data，不能只因未讀取模型輸出就排除適用。純本機日誌與網路讀取應分開評估，後者未驗證獲授權。[S1][S15]

競品 UsageBar 以官方 Codex App Server 取得用量；是否適用 Revlimiter 未驗證。[S11][S52]

**Google：Antigravity 補充條款與 Google 通用條款**（https://antigravity.google/terms ；https://policies.google.com/terms?hl=en ）[S16][S17]

> using automated means to access content from any of our services in violation of the machine-readable instructions on our web pages

補充條款把 Google 通用條款納入適用文件。README 寫的是呼叫本機 Antigravity 語言伺服器，並在 hub 模式讀該程序環境的 CSRF token；以上網頁機器可讀指示條款不能直接判定 loopback 合規或違規。第三方介接與權杖用途仍未驗證。[S1][S16][S17]

| 情況 | Anthropic | OpenAI | Google | 依據 |
| --- | --- | --- | --- | --- |
| 免費開源發佈 | 高；免費不構成自動存取例外 | 高；程式化讀取用量資料可能落入限制 | 中、待確認；本機介接授權及權杖使用未明 | [S1][S14][S15][S16][S17] |
| 自願贊助 | 高；不提供專屬功能仍未解決存取限制 | 高；贊助不改變實際存取方式 | 中、待確認；無對價贊助不代表取得權限 | [S14][S15][S16][S17] |
| 收費 Pro | 高；不以未獲允許的介接作付費功能 | 高；避免把未確認的端點做成付費依賴 | 高度審查；先確認可商用的替代介面與權杖用途 | [S14][S15][S16][S17] |

降風險建議：逐一向上游確認帳戶條款與允許的存取方式，保存書面答覆。優先選官方文件明示允許的介面，另行驗證純本機資料來源；無法確認時停用該整合並同步修改草稿。維持本機處理和既有憑證揭露，不收集使用者 token、不跨帳號共享、不繞過上游的限制。1.0.0 的自願贊助不綁權限、功能或支援承諾。[S1][S14][S15][S16][S17]

## 推廣管道

### 英文國際

| 管道 | 自我推廣規則 | 受眾與適合度 | 建議時機 | 是否推薦 | 來源 |
| --- | --- | --- | --- | --- | --- |
| Show HN | 提交自己做、可以試用的作品；標題用 Show HN:，不動員投票、不重貼。標題上限 80，見站內討論（此數字為二手來源）。 規則：「Please don't put generated text in HN posts. Write your text yourself—HN is for sharing between humans.」[S44] | 技術開發者；直接展示可下載作品 | T0 | 是 | [S18][S19][S44] |
| Reddit／r/SideProject | 發前讀版規；以開發者身分做一則原創分享，不跨版洗文；若當日版規或帳號限制不允許則跳過 | 獨立開發者；適合交代開發動機 | T+3 | 是，視當日規則 | [S20] |
| Product Hunt | 直接連可下載頁；官方欄位限制為 tagline 60、description 500 字元。使用免費上架，不請人投票 | 工具採用者；安裝連結確認後再投 | T+7 | 是 | [S21] |
| X | 遵循 Authenticity 規則，不大量重複發文或操弄互動；使用一般 280 字元貼文 | 英文工具使用者；適合短版介紹 | T+1 | 是 | [S22][S46] |
| Open Source Mac Apps 清單 | 以 PR 提交並符合收錄準則；沒有確認符合維護與收錄條件前不投 | 找 macOS 開源工具的受眾 | T+30 後重評 | 否，首月先不投 | [S24] |

### 台灣中文

| 管道 | 自我推廣規則 | 受眾與適合度 | 建議時機 | 是否推薦 | 來源 |
| --- | --- | --- | --- | --- | --- |
| Threads | 單篇貼文正文上限 500 字元；依 Meta 垃圾內容政策，不重複洗文或人為灌互動 | 台灣開發者及 macOS 使用者；繁中 README 容易接續 | T+1 | 是 | [S23][S53] |
| PTT Soft_Job | 以看板置底及板主公告為準；自推產品是否允許未驗證 | 軟體從業者；就業主題與工具發佈不完全相符 | 首月不投 | 否 | [S25] |
| Facebook Soft & Share 社群 | 以社團管理員的 Rules／置頂為準；目前自推規則未驗證 | 開發者受眾，但社團許可未核實 | 首月不投 | 否 | [S29] |

## 發佈時程

T0 定義為 GitHub repo 公開且 1.0.0 Release 與 DMG 可匿名下載當天。未列出的日期不另發文，維護者處理留言、安裝回報與上游異常。[S1][S2][S18][S21][S26]

1. **T−7 前**｜本機／GitHub：決定整合啟用範圍，見 `checklist.md` 第 1 步。[S1][S45]
2. **T−5**｜macOS：測試安裝與首次啟動，見 `checklist.md` 第 2 步。[S1]
3. **T−3**｜Ko-fi／PayPal：查核贊助資格，見 `checklist.md` 第 3 步。[S32][S33]
4. **T−1**｜各發佈平台：檢查 `posts-en.md`「Show HN」、「Reddit」、「Product Hunt」、「X」及 `posts-zh-TW.md`「Threads」，見 `checklist.md` 第 4 步。[S18][S20][S21][S22][S23]
5. **T0**｜GitHub、HN：公開發行、設定 metadata、發 Show HN；參考 `repo-metadata.md`「GitHub repo metadata 建議」與 `posts-en.md`「Show HN」事實提綱，見 `checklist.md` 第 6–8 步。[S1][S18][S44][S26]
6. **T+1**｜Threads、X：發 `posts-zh-TW.md`「Threads」和 `posts-en.md`「X」，見 `checklist.md` 第 9 步。[S22][S23]
7. **T+3**｜Reddit：視版規發 `posts-en.md`「Reddit」下的「r/SideProject」，見 `checklist.md` 第 10 步。[S20]
8. **T+7**｜Product Hunt、GitHub：發 `posts-en.md`「Product Hunt」並備份數據，見 `checklist.md` 第 11 步。[S21][S26][S27]
9. **T+14**｜GitHub：檢查安裝與成效，見 `checklist.md` 第 12 步。[S26][S27]
10. **T+21**｜GitHub：備份流量並整理需求，見 `checklist.md` 第 13 步。[S27]
11. **T+30**｜GitHub：複查指標並決定是否評估 Pro，見 `checklist.md` 第 14 步。[S26][S27][S28]

## 成效追蹤

以下是供維護者執行的唯讀命令；以 T0 做基準，T+7、+14、+21、+30 記錄時間和讀值。流量端點是近 14 天視窗且需適當權限，保存逐日資料，同一天不要重複加總；跨日或跨站也不要把 unique 相加當成全月唯一使用者。[S26][S27][S28]

```sh
gh api repos/stanleyoho/revlimiter/releases --paginate --jq '.[] | select(.tag_name == "v1.0.0") | .assets[] | select(.name | endswith(".dmg")) | [.name,.download_count] | @tsv'
gh api repos/stanleyoho/revlimiter/traffic/views
gh api repos/stanleyoho/revlimiter/traffic/popular/referrers
gh api repos/stanleyoho/revlimiter --jq '.stargazers_count'
gh issue list --repo stanleyoho/revlimiter --state all --limit 100
```

- **觸及和採用代理指標**：T+7 若未達 50 次正式 DMG 下載或 200 次頁面瀏覽，先核對連結、來源與安裝流程；是主觀早期診斷門檻。下載包含重複下載，瀏覽不等於安裝。若 release 換資產，分段保留讀值。[S26][S27]
- **安裝與上游問題**：相同失敗有 3 位不同使用者回報就優先重現，屬主觀門檻；GitHub Issues 及貼文留言人工歸類，重複留言不重算。[S1][S28]
- **付費訊號**：若已開通 Ko-fi，每週從後台記錄去重贊助者，從公開回饋人工整理相同需求及明確付費意願；贊助與意願分記。T+30 依下節門檻決策。[S28][S32]

## 變現

### 贊助平台

費率與區域政策查詢日為 2026-12-02。各平台資格仍受帳戶審核及支付商限制。[S30][S31][S32][S33][S34][S35][S36]

| 平台 | 台灣居民能否收款 | 手續費 | 撥款方式 | 來源 |
| --- | --- | --- | --- | --- |
| GitHub Sponsors | 否；以官方支援地區清單判斷，未列台灣。此處只談台灣居民直接加入 | 個人帳戶贊助免 GitHub 費；組織贊助最高 6%（依付款方式） | Stripe 為直接收款途徑，仍須符合資格 | [S30][S31] |
| Ko-fi | 未驗證；Ko-fi 官方說明可連接 PayPal，但未找到明列台灣創作者資格的原文。台灣 PayPal 不支援以台灣帳戶付款給台灣帳戶，另見 [S47] | 一次性贊助在免費方案可 0% 平台費；其他模式／功能可為 5%，另加 PayPal 費 | 款項直接入 PayPal 或 Stripe；台灣採 PayPal，提款依帳戶規則 | [S32][S33] |
| Buy Me a Coffee | 否；官方 Stripe 撥款名單未列台灣 | 平台 5%，另有刷卡費及 Stripe 撥款處理費 | Stripe 撥款至銀行帳戶 | [S34][S35] |
| Open Collective | 未驗證；須指定 fiscal host 並取得其對台灣付款的確認 | host 費及支付處理費依 host；不能用單一費率代表所有方案 | 依 host 核准支出，再由 host 透過 PayPal 或其他支援方式支付 | [S36] |

1.0.0 將 Ko-fi 的一次性、自願贊助列為首選查核方案。須先向 Ko-fi 確認台灣帳戶能連接、收款並提款，才上架連結；未確認時先發免費版。PayPal 台灣說明：「At the moment, PayPal only supports sending international payments to PayPal accounts registered outside of Taiwan.」這是付款端限制，不能用來證明 Ko-fi 收款資格。[S47][S30][S32][S33][S34][S36]

### Pro 觸發條件

- 在 T+30 或其後每月複查，三項同時達標才排評估：正式 1.0.0 DMG 累計至少 **300 次下載**（主觀門檻，建立足以觀察的試用樣本）、repo 至少 **100 星**（主觀門檻，另看公開關注訊號）、至少 **5 位不同使用者明確表示願為同一候選功能付費**（主觀門檻，辨別實際需求是否集中）。星數和下載不是付費意願，贊助不替代第三項。[S26][S28][S32]
- 待研究功能：可匯出且由使用者控制的本機報表、進階本機歷史篩選。優先評估不需新增上游憑證或端點的工作。[S1][S14][S15][S16]
- 開始做 Pro 前：排定 Apple Developer ID 簽署與公證流程；確認任何付費相關整合的上游授權或移除該依賴；確認台灣賣家資格、退款與稅務責任、授權碼與離線行為。這些是未來 Pro 的前置條件，1.0.0 維持原發佈方案。[S14][S15][S16][S37][S39][S42]

### Pro 收款平台

費率與政策查詢日為 2026-12-02。代收稅指平台處理交易適用的銷售稅／VAT，並非代繳維護者所得稅。[S37][S39][S40]

| 平台 | 台灣賣家能不能用 | 手續費 | 有沒有代收稅 | 有沒有授權碼 | 來源 |
| --- | --- | --- | --- | --- | --- |
| Gumroad | 是；官方撥款表列 Taiwan／TWD，仍須通過審核 | 直接銷售平台費 10% + US$0.50；Discover 為 30%。另核對付款處理費 | 有，Merchant of Record | 有，License Keys 與驗證 API | [S37][S38][S42] |
| Paddle | 是；官方賣家排除名單未列台灣，仍須審核 | 標準 5% + US$0.50／交易 | 有，Merchant of Record | 新版內建授權碼未驗證；預算先以自管授權估算 | [S39][S40] |
| Lemon Squeezy | 否，新賣家；官方已停止新註冊，預定 2027-03-31 停止服務 | 歷史牌價與退場期間新案適用費率未核實，不用於預算 | 既有商店有；退場後須重新確認替代平台 | 既有商店有；官方遷移比較說明替代方案差異 | [S41] |

首選先拿 Gumroad 做台灣賣家、授權碼與退款的可行性驗證。Mac App Store 不適合直接沿用現有架構：Apple 要求 sandbox，既有流程依賴讀取其他工具的檔案、Keychain 項目及本機程序資訊；需要先在沙盒建置逐項驗證可用的權限或替代方案，才能判斷是否改走商店。[S1][S37][S42][S43]

## 未驗證

- 官方 Codex App Server 是否適用 Revlimiter。驗證方法：讀官方文件的帳戶驗證、版本相容性與 `account/rateLimits/read` 說明，確認使用條款及欄位符合目前需求，再用支援的帳戶與 CLI 版本測試。[S1][S52]

- 競品表仍未列明的授權、分發通路和公證狀態。驗證方法：以 GitHub LICENSE、Apple 簽章查驗和正式 App Store／Homebrew 上架資料核對。[S6][S8][S9][S50]
- Revlimiter 的公開星數、正式版最新下載位置、自建 tap 可用性。驗證方法：T0 匿名開啟 repo 和 release，並在獨立的 tap 驗收實際安裝。[S1][S2][S26]
- 目前三家針對 README 所寫方式的第三方授權，以及與不同帳戶方案的條款差異。驗證方法：取得帳戶方案適用條款與上游書面確認，並獨立檢查替代介面的使用範圍。[S14][S15][S16][S17]
- r/SideProject 帳號限制、Threads 規則頁即時全文、Soft_Job 和 Soft & Share 當日自推規則及當前 HN 表單實測上限。驗證方法：發佈前看當日規則、置頂文章及實際送出表單欄位；社團未明確允許就不投。[S18][S19][S20][S23][S25][S29]
- Ko-fi 對台灣創作者的地區資格及 PayPal 對特定收款帳戶的最終審核、Open Collective 對台灣個人的指定 host 撥款、Paddle 當前內建授權碼。驗證方法：向支付平台或所選 host 確認帳戶國別及撥款條件；Pro 前在核准帳戶以測試模式核對授權流程及當期費率。[S32][S33][S36][S39][S40][S41]

## 來源

- [S1] Revlimiter README（另見本 worktree 的 README.md） — https://github.com/stanleyoho/revlimiter/blob/main/README.md（查詢 2026-12-02）
- [S2] Revlimiter CHANGELOG（另見本 worktree 的 CHANGELOG.md） — https://github.com/stanleyoho/revlimiter/blob/main/CHANGELOG.md（查詢 2026-12-02）
- [S3] CodexBar README 與 repo 星數 — https://github.com/steipete/CodexBar（查詢 2026-12-02）
- [S4] CodexBar v0.85.0 — https://github.com/steipete/CodexBar/releases/tag/v0.85.0（查詢 2026-12-02）
- [S5] CodexBar Antigravity 文件 — https://github.com/steipete/CodexBar/blob/main/docs/antigravity.md（查詢 2026-12-02）
- [S6] kubilayege UsageBar README 與 repo 星數 — https://github.com/kubilayege/UsageBar（查詢 2026-12-02）
- [S7] kubilayege UsageBar v1.7.7 — https://github.com/kubilayege/UsageBar/releases/tag/v1.7.7（查詢 2026-12-02）
- [S8] vineellabs usagebar README — https://github.com/vineellabs/usagebar（查詢 2026-12-02）
- [S9] idark7 UsageBar README 與 repo 星數 — https://github.com/idark7/UsageBar（查詢 2026-12-02）
- [S10] idark7 UsageBar v3.0.1 — https://github.com/idark7/UsageBar/releases/tag/v3.0.1（查詢 2026-12-02）
- [S11] abdelrahmanmagdii UsageBar README 與 repo 星數 — https://github.com/abdelrahmanmagdii/usage-tracker（查詢 2026-12-02）
- [S12] abdelrahmanmagdii UsageBar v0.2.6 — https://github.com/abdelrahmanmagdii/usage-tracker/releases/tag/v0.2.6（查詢 2026-12-02）
- [S13] Revlimiter 繁中 README（另見本 worktree 的 README.zh-TW.md） — https://github.com/stanleyoho/revlimiter/blob/main/README.zh-TW.md（查詢 2026-12-02）
- [S14] Anthropic Consumer Terms — https://www.anthropic.com/legal/consumer-terms（查詢 2026-12-02）
- [S15] OpenAI Terms of Use — https://openai.com/policies/terms-of-use/（查詢 2026-12-02）
- [S16] Google Antigravity Terms — https://antigravity.google/terms（查詢 2026-12-02）
- [S17] Google Terms of Service — https://policies.google.com/terms?hl=en（查詢 2026-12-02）
- [S18] Show HN Guidelines — https://news.ycombinator.com/showhn.html（查詢 2026-12-02）
- [S19] HN 標題上限討論（二手來源） — https://news.ycombinator.com/item?id=29094764（查詢 2026-12-02）
- [S20] r/SideProject 版規入口 — https://www.reddit.com/r/SideProject/about/rules/（查詢 2026-12-02）
- [S21] Product Hunt 建立產品頁官方說明 — https://help.producthunt.com/en/articles/17834537-4-build-your-product-page（查詢 2026-12-02）
- [S22] X Authenticity 政策 — https://help.x.com/en/rules-and-policies/authenticity（查詢 2026-12-02）
- [S23] Meta Spam 政策（讀取受限） — https://transparency.meta.com/policies/community-standards/spam/（查詢 2026-12-02）
- [S24] Open Source Mac Apps 貢獻規範 — https://github.com/serhii-londar/open-source-mac-os-apps/blob/master/CONTRIBUTING.md（查詢 2026-12-02）
- [S25] PTT Soft_Job 看板入口 — https://www.ptt.cc/bbs/Soft_Job/index.html（查詢 2026-12-02）
- [S26] GitHub Releases REST API — https://docs.github.com/en/rest/releases/releases（查詢 2026-12-02）
- [S27] GitHub Repository Traffic REST API — https://docs.github.com/en/rest/metrics/traffic（查詢 2026-12-02）
- [S28] GitHub Repository REST API — https://docs.github.com/en/rest/repos/repos#get-a-repository（查詢 2026-12-02）
- [S29] Soft & Share 社團入口（規則未核實） — https://www.facebook.com/groups/softnshare/（查詢 2026-12-02）
- [S30] GitHub Sponsors 官方支援地區及費用說明 — https://docs.github.com/en/sponsors/getting-started-with-github-sponsors/about-github-sponsors（查詢 2026-12-02）
- [S31] GitHub Sponsors 收款設定 — https://docs.github.com/en/sponsors/receiving-sponsorships-through-github-sponsors/setting-up-github-sponsors-for-your-personal-account（查詢 2026-12-02）
- [S32] Ko-fi 平台費及收款說明 — https://help.ko-fi.com/hc/en-us/articles/360002506494-Does-Ko-fi-take-a-fee（查詢 2026-12-02）
- [S33] PayPal 台灣商業收款費用 — https://www.paypal.com/tw/business/paypal-business-fees?locale.x=en_US（查詢 2026-12-02）
- [S34] Buy Me a Coffee 官方撥款地區 — https://help.buymeacoffee.com/en/articles/6258038-supported-countries-for-payouts-on-buy-me-a-coffee（查詢 2026-12-02）
- [S35] Buy Me a Coffee 費用 — https://help.buymeacoffee.com/en/articles/8105744-how-to-calculate-charges-on-your-payment（查詢 2026-12-02）
- [S36] Open Collective fiscal hosts — https://documentation.opencollective.com/fiscal-hosts/fiscal-hosts（查詢 2026-12-02）
- [S37] Gumroad Pricing — https://gumroad.com/pricing（查詢 2026-12-02）
- [S38] Gumroad Getting Paid — https://gumroad.com/help/article/13-getting-paid（查詢 2026-12-02）
- [S39] Paddle Pricing — https://www.paddle.com/pricing（查詢 2026-12-02）
- [S40] Paddle 支援的賣家地區 — https://www.paddle.com/help/start/intro-to-paddle/which-countries-are-supported-by-paddle（查詢 2026-12-02）
- [S41] Lemon Squeezy 退場／遷移 — https://docs.lemonsqueezy.com/migration（查詢 2026-12-02）
- [S42] Gumroad License Keys — https://gumroad.com/help/article/76-license-keys（查詢 2026-12-02）
- [S43] Apple App Sandbox — https://developer.apple.com/documentation/security/app-sandbox（查詢 2026-12-02）
- [S44] Hacker News Guidelines — https://news.ycombinator.com/newsguidelines.html（查詢 2026-12-02）
- [S45] Claude Code Legal and compliance — https://code.claude.com/docs/en/legal-and-compliance（查詢 2026-12-02）
- [S46] X Counting Characters（一般貼文上限 280；每個 URL 計 23） — https://docs.x.com/fundamentals/counting-characters（查詢 2026-12-02）
- [S47] PayPal TW How do I send payments? — https://securepayments.paypal.com/tw/cshelp/article/how-do-i-send-payments-help293?locale.x=en_TW（查詢 2026-12-02）
- [S48] QuotaBar README 與 GitHub 星數 — https://github.com/QuotaBar/QuotaBar（查詢 2026-12-02）
- [S49] QuotaBar 最新正式 Release — https://github.com/QuotaBar/QuotaBar/releases/latest（查詢 2026-12-02）
- [S50] AgentLimits README 與 GitHub 星數 — https://github.com/Nihondo/AgentLimits（查詢 2026-12-02）
- [S51] AgentLimits v1.3.2 — https://github.com/Nihondo/AgentLimits/releases/tag/v1.3.2（查詢 2026-12-02）
- [S52] Codex App Server 官方文件 — https://learn.chatgpt.com/docs/app-server（查詢 2026-12-02）
- [S53] Meta Threads 官方介紹（貼文正文上限 500 字元） — https://about.fb.com/news/2023/07/introducing-threads-new-app-text-sharing/（查詢 2026-12-02）
- [S54] vineellabs usagebar 最新 commit（GitHub REST API） — https://api.github.com/repos/vineellabs/usagebar/commits?per_page=1（查詢 2026-12-02）
