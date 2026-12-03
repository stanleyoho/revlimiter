# Security policy

## Reporting a vulnerability

Report it privately through GitHub: open the repository's **Security** tab and choose **Report a vulnerability**. Please do not open a public issue for a security problem.

## Never post secrets

In any public issue, pull request or discussion, never post:

- access tokens or refresh tokens,
- the contents of `~/.codex/auth.json`,
- request headers or logs that contain an `Authorization` header.

If you pasted one by mistake, revoke it by signing out and back in to that tool, then edit or delete the post.

## What Revlimiter reads

Revlimiter reads Codex account credentials from `~/.codex/auth.json` and sends the access token and account ID only to the Codex usage endpoint at `chatgpt.com`. The full list of hosts, files read and files written is in the [Privacy & security section of the README](README.md#privacy--security).
