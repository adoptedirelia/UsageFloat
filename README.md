# 用量速览

在 Mac 上查看 Claude、Codex、AGY 各周期的**已用额度**。运行时，Dock 和菜单栏都会显示图标。

## 安装

1. 从 [GitHub Releases](../../releases/latest) 下载适用于 Apple 芯片的 ZIP 压缩包。需要 macOS 13 或更高版本。
2. 解压后将「用量速览.app」拖入应用程序文件夹，双击打开。此版本仅做了本地签名，未通过 Apple 公证。若系统阻止打开，可以按下方说明从源码构建。
3. 分别安装并登录需要查看的命令行工具。没有安装的服务会显示暂无数据，其他服务仍可独立更新。

## 怎么用

- 点 Dock 图标可以重新显示悬浮窗。右键 Dock 图标可刷新或恢复窗口位置。
- 拖动标题可以移动，图钉切换置顶，双箭头切换精简模式。精简模式每项显示已用比例最高的周期。
- 点服务名称或进度条，就能看具体重置时间和数据来源。横线代表服务未提供时间。左上角箭头返回。
- 单击菜单栏柱状图可以隐藏或显示。隐藏时暂停定时查询。右键菜单栏图标或点击窗内的「…」可以更改刷新间隔、恢复位置或退出。
- 可见时默认每 3 分钟更新一次，也可以点击右下角立即刷新。查询失败时会短暂保留未重置的上次读数并标为快照。快照时间以数据来源为准，底部显示上次检查时间。

## 数据怎么来

- **Claude** 在一个已经由你信任的本地目录中，用自带的独立伪终端运行 `claude --safe-mode --ax-screen-reader --no-chrome /usage`。应用按 [Claude Code 的 /usage 页面](https://code.claude.com/docs/en/commands) 读取当前会话、所有模型及单独模型的周额度。它只从 `~/.claude.json` 解码各目录的信任标记，不会接受提示、修改状态栏或读取对话记录。页面格式变化、未登录、没有已信任目录或服务限流都可能导致无法读取。可在终端用 `/usage` 核对。查询进程结束后不保存终端文本。
- **Codex** 优先读取本机最近两分钟内的配额事件。记录较旧时，通过 [Codex App Server](https://learn.chatgpt.com/docs/app-server) 的 `account/rateLimits/read` 查询，失败时回退到仍在额度周期内的最近本机记录。仅显示服务返回的周期。切换账号后短时间内快照可能对应上个账号。
- **AGY** 读取 [Antigravity CLI](https://antigravity.google/docs/cli/commands/usage/) 的 `agy usage --json`，将模型组各周期的剩余比例转换为已用比例。AGY 下的 Claude/GPT 组与独立 Claude 和 Codex 订阅分开计算。查询时只给子进程设置 `AGY_CLI_DISABLE_AUTO_UPDATE=true`。

应用使用各命令行工具现有的登录状态。它不要求输入密码或 API 密钥，也不自建网络服务。三款工具可能按各自设置联网及记录运行信息。应用不设置开机自启。退出后可从个人应用程序目录移除。

## 从源码构建

在此目录用 `./Tests/run.sh` 运行离线测试，用 `./build.sh` 为本机架构编译并本地签名，产物在同目录的 `用量速览.app`。目标系统为 macOS 13 以上，构建需要 Swift 和 macOS SDK，无第三方库。执行 `./package.sh` 会在 `dist/` 生成 ZIP 及 SHA-256 校验文件，并解压验证签名。图标生成代码在 `Tools/Icon.swift`。若要替换已安装版本，先从「…」菜单退出再复制。
