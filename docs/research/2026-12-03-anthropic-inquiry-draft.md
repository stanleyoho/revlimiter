Channel: Claude Help Center support messenger, via Get help
Subject: Permission request for read-only Claude Code subscription usage in Revlimiter

Hello Anthropic Product Support,

I maintain Revlimiter, a free, open-source macOS menu bar app. Before releasing version 1.0.0 publicly, I would like written guidance on which methods Anthropic permits for showing Claude Code subscription usage. Could you route this inquiry to the team that can clarify third-party authentication and permitted use?

In the current implementation, Revlimiter starts polling in the background after launch, normally every 60 seconds. HTTP 401 or 403 and a missing Keychain entry keep the 60-second base interval. Network errors and other HTTP failures use exponential backoff capped at 600 seconds. For HTTP 429, the app uses the longer of its backoff interval and any numeric `Retry-After`, capped at 600 seconds. If a snapshot shows an upcoming limit reset, the app makes one request just after the reset when this would precede the scheduled poll and the last request was not rate-limited. For each poll, the app rereads the OAuth access token from the existing Claude Code entry in the user's macOS Keychain, subject to macOS permissions. It uses the token as a Bearer credential in a read-only GET to Anthropic's `https://api.anthropic.com/api/oauth/usage` endpoint. The app uses the response to display the user's plan usage and reset times. The app runs on the user's Mac, has no backend for this feature, and sends the token only to Anthropic for that request. It does not send prompts, run model requests on the user's behalf, or upload credentials or usage data to us. A separate, opt-in Insights feature computes statistics from local Claude Code session metadata on the Mac without making a network request.

1. Under Anthropic's Consumer Terms, Usage Policy, and Claude Code authentication guidance, may a publicly distributed third-party app use the user's existing Claude Code OAuth token for the read-only usage endpoint and make periodic background requests using the polling and backoff schedule described above?
2. If that direct request is not permitted, which alternatives are allowed? In particular, may a user-configured Claude Code statusline script pass the documented five-hour and seven-day percentage and reset fields to a local companion app, or may such an app display fields from a user-triggered native `/usage` command?
3. Does the answer for the native CLI depend on whether the user runs `/usage` manually, explicitly triggers it from a companion app, or enables periodic refresh through the companion app?
4. Is there a supported interface for reading personal subscription quota without accessing a session credential, and what plan, freshness, or distribution restrictions apply?
5. If any of these paths require written permission or a separate agreement, could you point me to the correct approval process and clarify which plans, authentication methods, and request frequencies it would cover?

Thank you,
[Your name]
[GitHub URL]
