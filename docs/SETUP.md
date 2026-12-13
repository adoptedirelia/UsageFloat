# Set up UsageFloat

Set up only the services you use. If you already use a service in Terminal, skip to its quota check below. These checks work without sending a prompt to a model.

1. Open **…** in UsageFloat and choose **Services**. Turn off any service you want UsageFloat to stop checking. It remembers your choices.
2. Open Terminal on the same Mac and sign in through the provider’s command-line tool. Run the steps for that service below.
3. Return to UsageFloat and click the refresh arrow. The main window shows each enabled service with a valid reading, including **0% used**. If a service is missing, open **Services** to see its status and **Setup Guide**.

**Keep your credentials private.** UsageFloat uses the tools’ existing sign-ins. Never paste an API key, password, or sign-in code into UsageFloat. The bars show how much of a plan or model-group limit you have used. For API spending and invoices, use the provider’s billing dashboard.

The optional install commands below download and run each provider’s official installer. Follow the linked instructions if you prefer another installation method. Open a new Terminal window after installing.

## Claude Code

**Install** [Claude Code for macOS](https://code.claude.com/docs/en/overview) if the `claude` command is missing.

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

**Sign in** with the Claude account that has your plan. Run `claude auth login` if needed, then check the [active sign-in](https://code.claude.com/docs/en/cli-reference).

```sh
claude --version
claude auth status --text
```

**Check quotas.** In a project folder under your home directory that you trust, start `claude`. Complete the first-run steps, then enter [`/usage`](https://code.claude.com/docs/en/commands) at the Claude Code prompt. Look for the current session, weekly limit across all models, and any model-specific weekly limits.

UsageFloat runs `/usage` in safe mode in a directory you have already trusted. It checks trust flags in `~/.claude.json` and never confirms a trust prompt for you. If you see only costs or token counts, check the account and [authentication method](https://code.claude.com/docs/en/authentication). Console or API billing may provide no subscription percentages.

## Codex

**Install** the [Codex CLI](https://learn.chatgpt.com/docs/codex/cli) if needed.

```sh
curl -fsSL https://chatgpt.com/codex/install.sh | sh
```

**Sign in** through the browser with the ChatGPT account you want to monitor. Run `codex login` if needed, then confirm the [login mode](https://learn.chatgpt.com/docs/developer-commands?surface=cli).

```sh
codex --version
codex login status
```

**Check quotas.** Start `codex`, then enter `/status` in the Codex prompt. Look for rate limits. A weekly limit alone is a valid result. An API key sign-in may have no ChatGPT plan limits to display.

UsageFloat prefers quota events from the last two minutes in local Codex session logs. Otherwise, it queries [Codex App Server](https://learn.chatgpt.com/docs/app-server). If you switched accounts, check the timestamp on a snapshot and compare it with `/status`. A recent event can still reflect your previous account.

## Antigravity (AGY)

**Install** the [Antigravity CLI](https://antigravity.google/docs/getting-started/?tab=cli) if needed.

```sh
curl -fsSL https://antigravity.google/cli/install.sh | bash
```

**Sign in.** Run `agy --version` and check for version **1.5.22 or later**. Start `agy` in a folder you trust. Follow [Google’s sign-in steps](https://antigravity.google/docs/install/) for your account. For a personal Google Account, choose Google OAuth and finish in the browser.

**Check quotas.** Enter `/usage` in Antigravity, or run this command in a new Terminal window.

```sh
agy usage
```

[AGY reports remaining quota](https://antigravity.google/docs/cli/commands/usage/). UsageFloat converts it to the percentage used for each model group. It shows five-hour and weekly limits when the CLI provides a remaining fraction. AGY’s Claude/GPT group has separate limits from your own Claude and Codex plans. Gemini API key sign-ins do not support `agy usage`.

## If a service is missing

- **Check the service switch.** In **… → Services**, enable the service and review its diagnostic message. If the CLI itself shows no quota, confirm the account, network connection, and plan first.
- **Check the executable.** Run `command -v claude`, `command -v codex`, or `command -v agy` in Terminal. UsageFloat looks in `~/.local/bin`, `/opt/homebrew/bin`, and `/usr/local/bin`. It also checks `/Applications/Codex.app/Contents/Resources/codex`. A shell alias, a version manager, or a custom installation directory can make a tool available only in Terminal.
- **Check the profile.** Finder launches can use different settings from your shell. UsageFloat uses Claude’s default profile and normally looks for Codex sessions in `~/.codex/sessions`. A shell-only profile or remote SSH login may use a different account.
- **Check freshness.** If the CLI limits how often you can check, choose a longer refresh interval under **…**. The footer shows the last check. A snapshot can be older. A dash in the countdown means the reset time was unavailable.
