# 用量速览接入教程

只需接入自己使用的服务。如果已经在终端使用某项服务，可以直接跳到对应的「核对额度」。以下检查无需向模型发送提示词。

1. 点击用量速览中的 **…**，打开**服务**面板。关掉不需要的服务即可停止查询，应用会记住选择。
2. 在同一台 Mac 上打开「终端」，按照下方对应服务的步骤，通过官方命令行工具登录。
3. 回到用量速览，点击刷新箭头。主窗只显示已开启且有有效读数的服务，**已用 0%** 也会显示。若某项服务没有出现，可在**服务**面板查看诊断信息并打开**接入教程**。

**请保管好登录信息。** 用量速览沿用各命令行工具的登录状态。请勿在本应用中粘贴 API 密钥、密码或登录验证码。进度条显示套餐或模型组的已用比例。API 消费金额和账单请到对应服务的计费页面查看。

下方可选的安装命令会下载并运行各家官方安装脚本。也可以通过相应的官方链接选择其他安装方式。安装后请打开一个新的终端窗口。

## Claude Code

**安装。** 如果终端找不到 `claude` 命令，按 [Claude Code 的 macOS 安装说明](https://code.claude.com/docs/en/overview)操作。

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

**登录。** 请使用持有 Claude 套餐的账号。如果尚未登录，先运行 `claude auth login`，再检查[登录状态](https://code.claude.com/docs/en/cli-reference)。

```sh
claude --version
claude auth status --text
```

**核对额度。** 在用户主目录下进入一个自己信任的项目文件夹，运行 `claude`。完成首次启动设置后，在 Claude Code 的输入框中输入 [`/usage`](https://code.claude.com/docs/en/commands)。查看当前会话、全模型周额度和单独列出的模型周额度。

用量速览会从 `~/.claude.json` 读取目录信任标记，在已信任的目录中以安全模式运行 `/usage`。它不会替你接受信任提示。如果只看到费用或 Token 数，请检查账号及[登录方式](https://code.claude.com/docs/en/authentication)。使用 Console 或 API 计费时，可能没有订阅套餐的百分比。

## Codex

**安装。** 如果尚未安装 [Codex CLI](https://learn.chatgpt.com/docs/codex/cli)，可运行以下命令。

```sh
curl -fsSL https://chatgpt.com/codex/install.sh | sh
```

**登录。** 如有需要，运行 `codex login`，在浏览器里登录要查看的 ChatGPT 账号，再确认[登录方式](https://learn.chatgpt.com/docs/developer-commands?surface=cli)。

```sh
codex --version
codex login status
```

**核对额度。** 运行 `codex`，在 Codex 的输入框中输入 `/status` 查看额度。只返回周额度也属正常。使用 API 密钥登录时，可能没有可显示的 ChatGPT 套餐额度。

用量速览优先读取最近两分钟的本机 Codex 额度事件，缺少新记录时通过 [Codex App Server](https://learn.chatgpt.com/docs/app-server) 查询。如果刚切换账号，请查看快照时间并与 `/status` 核对。最近的记录可能仍属于上一个账号。

## Antigravity（AGY）

**安装。** 如果尚未安装 [Antigravity CLI](https://antigravity.google/docs/getting-started/?tab=cli)，可运行以下命令。

```sh
curl -fsSL https://antigravity.google/cli/install.sh | bash
```

**登录。** 运行 `agy --version`，确认版本为 **1.5.22 或更高版本**。在自己信任的文件夹内运行 `agy`，根据账号类型按 [Google 登录说明](https://antigravity.google/docs/install/)操作。个人 Google 账号可选 Google OAuth，在浏览器中完成登录。

**核对额度。** 在 Antigravity 中输入 `/usage`，或新开一个终端窗口，运行以下命令。

```sh
agy usage
```

[AGY 显示剩余额度](https://antigravity.google/docs/cli/commands/usage/)，用量速览会将其换算成各模型组的已用比例。应用只显示提供剩余比例的 5 小时和周额度。AGY 下的 Claude/GPT 组与独立的 Claude、Codex 套餐分开计算。使用 Gemini API 密钥登录时不支持 `agy usage`。

## 服务没有出现时

- **检查开关。** 进入 **… → 服务**，打开对应服务并查看诊断信息。若命令行工具本身也没有显示额度，请先核对账号、网络和套餐。
- **检查安装位置。** 在终端运行 `command -v claude`、`command -v codex` 或 `command -v agy`。应用会在 `~/.local/bin`、`/opt/homebrew/bin`、`/usr/local/bin` 查找工具，也会检查 `/Applications/Codex.app/Contents/Resources/codex`。使用终端别名、版本管理器或自定义安装目录时，工具可能只在终端中可用。
- **检查登录环境。** 从访达打开应用时，环境可能与终端不同。用量速览使用 Claude 的默认配置，通常在 `~/.codex/sessions` 查找 Codex 会话。仅在终端配置的其他账号或远程 SSH 登录可能与本机应用使用的账号不同。
- **检查刷新时间。** 若服务提示查询过于频繁，可在 **…** 菜单中调长刷新间隔。底部显示最近一次检查时间，快照可能更早。倒计时显示横线时，表示暂时没有重置时间。
