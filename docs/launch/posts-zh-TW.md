# Revlimiter 1.0.0 發文草稿

由維護者本人發文。repo 公開後，把 `<REPO_URL>` 換成 https://github.com/stanleyoho/revlimiter，`<RELEASE_URL>` 換成 https://github.com/stanleyoho/revlimiter/releases/latest。

## Threads

每則上限 500 字元，實測含換行及替換後的完整網址。

主文實測 287／500 字元。
```
我做了 Revlimiter，讓我不用在幾個工具之間切換，就能在 macOS 選單列查看 Codex 和 Gemini（透過 Antigravity）的用量百分比。點開面板就能看各項限額的重置時間。它免費、開放原始碼，附繁體中文 README。

這個版本沒有經過 Apple 公證。請照 README 的「第一次開啟」步驟操作。

Revlimiter 是獨立專案，與 Anthropic、OpenAI、Google 無關。

https://github.com/stanleyoho/revlimiter/blob/main/README.zh-TW.md#第一次開啟
```

回覆實測 256／500 字元。
```
補充一下資料來源：Revlimiter 讀取 Codex CLI 的登入檔，向 chatgpt.com 查詢 Codex 用量，並向本機 Antigravity 伺服器查詢 Gemini 用量。App 沒有自己的伺服器、帳號或遙測。

這個版本未經 Apple 公證，請照 README 的「第一次開啟」操作。Revlimiter 與 Anthropic、OpenAI、Google 無關。

下載：<RELEASE_URL>
```

## Facebook 開發者社團

發文前先讀該社團的規則和置頂公告。只在明確允許分享自家作品的社團發文。

內文實測 379 字元（含換行與替換後的完整網址）。
```
大家好，我做了一個免費開源的 macOS 選單列工具 Revlimiter（MIT 授權）。

選單列會顯示 Codex 和 Gemini（透過 Antigravity）的用量百分比，點開面板可看各項限額的重置時間。懸浮數字條可拖動，警告和危險門檻也能自行調整。

Revlimiter 沒有自己的伺服器、帳號或遙測。繁中 README 列出它會連哪些主機、讀取哪些資料。

這個版本沒有經過 Apple 公證，請照 README 的「第一次開啟」操作。Revlimiter 是獨立專案，與 Anthropic、OpenAI、Google 無關。

原始碼：<REPO_URL>
下載：<RELEASE_URL>
```
