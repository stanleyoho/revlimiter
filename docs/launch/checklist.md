# Revlimiter 1.0.0 發佈清單

1. T−7：1.0.0 保留 Codex 與 Antigravity。打開 [OpenAI Terms of Use](https://openai.com/policies/terms-of-use/)、[Antigravity Terms](https://antigravity.google/terms)及 [Google Terms of Service](https://policies.google.com/terms?hl=en)，逐句比對[報告「上游服務條款風險」](../research/2026-12-02-promotion-monetization.md#上游服務條款風險)的引文是否改版。核對兩份 README 的「支援的服務」與「隱私與安全」是否揭露非公開用量端點及讀取的憑證。若上游明文禁止現有介接，先停用該整合並同步更新兩份 README、[英文草稿](posts-en.md)、[繁中草稿](posts-zh-TW.md)與 [repo metadata](repo-metadata.md)，再繼續排程。
2. T−5：用乾淨的 macOS 帳號按 README 重跑 DMG 安裝與 First launch，核對 checksum 及隱私說明，避免暴露帳號或憑證。
3. T−3：由維護者註冊 Liberapay 並連上自己的 PayPal。成功才另開子任務 3b，把只供境外贊助者使用的連結加進 repo。失敗則 1.0.0 不放贊助連結。1.0.0 不賣功能。
4. T−1：備妥[英文草稿](posts-en.md)、[繁中草稿](posts-zh-TW.md)與維護者的回覆時段，重看平台規則。若調整草稿，重算實測字數。
5. T0 前：用 1.0.0 重拍目前啟用的用量面板（Codex 與 Gemini，若第 1 步停用整合則只顯示仍啟用的服務），存回 `docs/images/panel-en.png` 與 `docs/images/panel-zh-TW.png`，並在兩份 README 恢復對應截圖。
6. T0：由維護者公開 repo 與 1.0.0 Release。用未登入視窗確認 README、正式 DMG 下載與 First launch 錨點。記錄初始數字（DMG 下載、GitHub 流量及星數），供後續比較。
7. T0（repo 與 Release 公開後）：依 [repo metadata](repo-metadata.md) 設定描述、topics 與 homepage，其中 `gh repo edit` 需維護者確認後執行。
8. T0（確認匿名可下載後）：維護者本人發 GitHub 連結。參考 `posts-en.md`「Show HN」事實提綱，親自撰寫標題、內文與首則留言。不要貼生成文字或動員投票。
9. T+1：維護者本人發 `posts-zh-TW.md`「Threads」及 `posts-en.md`「X」，確認繁中 README 連結可用。
10. T+3：若當日版規與帳號資格允許，維護者本人發 `posts-en.md`「Reddit」下的「r/SideProject」。版規不明則跳過。
11. T+4：維護者讀 [r/macapps 版規](https://www.reddit.com/r/macapps/about/rules/)和[版主公告](https://www.reddit.com/r/macapps/comments/1xo5ky1/)，確認格式及帳號資格後本人發文。帳號不符獨立發文資格時，改由維護者本人在每月 The App Pile 討論串發短版。若討論串尚未開放，等開放後再讀該串規則。確認允許才發。
12. T+5：維護者本人發 `posts-zh-TW.md`「Facebook 開發者社團」。先讀社團規則和置頂公告，只在明確允許分享自家作品的社團發文。Soft & Share 的規則未驗證，這次不投。
13. T+7：維護者本人發 `posts-en.md`「Product Hunt」。僅用免費上架，若不符合提交條件就延後。用報告的唯讀指令備份流量與下載數。
14. T+14：備份流量，檢查安裝障礙、來源流量與下載變化，優先處理重複的安裝阻塞。首月不投 Open Source Mac Apps（serhii-londar/open-source-mac-os-apps）。日後符合收錄條件，由維護者依其 [CONTRIBUTING](https://github.com/serhii-londar/open-source-mac-os-apps/blob/master/CONTRIBUTING.md) 提 PR。
15. T+21：備份第二段流量，整理重複需求與仍未解決的安裝／上游問題。
16. T+30：重跑成效指標，按報告門檻決定觀察或評估 Pro。仍未確定的上游權限不能帶進付費版。
