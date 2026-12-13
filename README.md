# UsageFloat

**English** · [简体中文](README.zh-CN.md) · [Setup guide](docs/SETUP.md)

UsageFloat is a native macOS floating window for **Claude Code, Codex, and Antigravity**. Each bar shows the percentage of a quota you’ve used and the time until it resets. Click a service to see its data source and exact reset times.

## Switch languages in v1.3.0

Click **EN** in the title bar to switch to English or **中** to switch to Simplified Chinese. The interface switches immediately and remembers your choice across launches. You can also find **Language / 语言** under **…**, in the app menu, or by right-clicking the menu bar or Dock icon.

On first launch, UsageFloat starts in Simplified Chinese if Chinese is your first preferred macOS language. Otherwise, it starts in English. The app name in Finder and the Dock follows the system language.

## Install

1. On an Apple silicon Mac running macOS 13 or later, download the file ending in `macOS-arm64.zip` from the [latest release](../../releases/latest).
2. Unzip it, drag `用量速览.app` to Applications, and open it. The release uses an ad hoc signature and has no Apple notarization. If macOS blocks it, you can [build from source](#build-from-source).
3. Follow the [setup guide](docs/SETUP.md) for the services you use. An offline copy is available under **… → Setup Guide**. Sign in through each provider’s CLI. UsageFloat never asks for an API key.

To update, quit the running app before replacing it in Applications.

## Choose services

The main window automatically hides services without usable quota data. **0% used** is a valid reading and stays visible. Open **… → Services** to diagnose a missing service or switch off checks for one you don’t use. Your choices persist until you change them.

## Controls

| Action | How |
| --- | --- |
| Show or hide the window | Click the bar chart in the menu bar. Clicking the Dock icon brings the window back. |
| Position the window | Drag the title to move it. Click the pin to keep it above other windows. Right-click the Dock icon to return it to the upper-right corner. |
| Switch to compact view | Click the diagonal arrows. Each service shows the quota with the highest percentage used. |
| Refresh | Click the circular arrow or choose an interval under **…**. Automatic checks run every three minutes by default and pause while the window is hidden. |

A dash means the reset time is unavailable. The footer shows when UsageFloat last checked. A **snapshot** can be older than that check, especially after a failed request or an account switch.

## How UsageFloat reads quotas

- **Claude Code** — Opens [`/usage`](https://code.claude.com/docs/en/commands) in a temporary terminal using safe mode and screen-reader output. It reports session and weekly limits, including separate model limits when available. It reads project trust flags from `~/.claude.json` to select an already trusted directory under your home folder. If no such directory exists or the output format changes, check `/usage` in Claude Code.
- **Codex** — Looks for quota events in local session logs. If the latest usable event is at least two minutes old or missing, it requests `account/rateLimits/read` from the [Codex app server](https://learn.chatgpt.com/docs/app-server). If the request fails, a previous snapshot may remain visible until its quota resets. Only reported limits appear.
- **Antigravity (AGY)** — Uses [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage/) with AGY 1.5.22 or later. UsageFloat converts each model group’s remaining quota to a percentage used. AGY’s Claude/GPT group has its own limits, separate from standalone subscriptions.

## Privacy

UsageFloat uses your existing CLI sign-ins. It stores display preferences locally, keeps readings in memory, and discards the temporary Claude terminal output. The Codex reader filters for quota events and skips conversation messages. The CLIs may contact their providers and keep their own logs. UsageFloat has no separate backend.

## Build from source

Use a Mac with the Swift compiler and macOS SDK installed. Run these commands from the repository root. No third-party libraries are required.

```sh
./Tests/run.sh
./build.sh
open "用量速览.app"
```

The tests use offline fixtures. The build targets the current Mac’s architecture. To prepare a release, run `./package.sh`. It rebuilds the app, verifies the signature after extracting the archive, and writes the ZIP and its SHA-256 checksum to `dist/`.
