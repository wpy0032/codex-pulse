# Codex Pulse

Codex Pulse 是一个原生 macOS 顶部菜单栏应用，用来查看本机 Codex 的用量、限额和 Token 活动统计。

它直接读取 Codex 在本机生成的会话记录 `~/.codex/sessions`，不需要 API Key，不调用 OpenAI API，也不会上传任何数据。所有统计都在你的 Mac 本地完成。

## 效果图

![Codex Pulse 效果图](docs/images/codex-pulse-preview.png)

## 功能特点

- 顶部菜单栏常驻显示用量百分比和进度圆环
- 点击菜单栏图标打开小组件风格详情页
- 显示当前 Codex 额度使用比例和重置时间
- Token 用量统计：
  - 累计 Token 数
  - 峰值 Token 数
  - 最长任务时长
  - 当前连续使用天数
  - 最长连续使用天数
- Token 活动热力图，支持每日、每周、累计视图
- 多套半透明玻璃风配色
- 支持手动刷新和自动刷新
- 支持开机启动
- 本地统计缓存，启动后更快显示 Token 情况

## 系统要求

- macOS 14 或更高版本
- 已安装 Xcode Command Line Tools
- 本机已经运行过 Codex
- `~/.codex/sessions` 目录中已有 Codex 会话 `.jsonl` 文件

如果还没有安装 Xcode Command Line Tools，可以运行：

```bash
xcode-select --install
```

## 下载和安装

推荐普通用户直接下载 Release 安装包：

1. 打开 [Releases 页面](https://github.com/wpy0032/codex-pulse/releases)
2. 下载最新版本里的 `Codex-Pulse-v1.0.0.zip`
3. 解压后得到 `Codex Pulse.app`
4. 双击打开，或拖到“应用程序”文件夹后再打开

第一次打开时，如果 macOS 提示应用来自未识别开发者，可以在“系统设置 → 隐私与安全性”中允许打开。

启动后，Codex Pulse 会出现在 macOS 顶部菜单栏。点击菜单栏里的用量图标，就能展开详情页。

## 从源码构建

如果你想自己构建，可以克隆仓库：

克隆仓库：

```bash
git clone https://github.com/wpy0032/codex-pulse.git
cd codex-pulse
```

构建应用：

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

打开应用：

```bash
open "dist/Codex Pulse.app"
```

## 使用方法

- 查看用量：看顶部菜单栏里的百分比和进度圆环。
- 查看详情：点击菜单栏图标，打开 Codex Pulse 面板。
- 刷新数据：点击面板右上角刷新按钮。
- 切换统计视图：在 Token 统计里选择“每日 / 每周 / 累计”。
- 切换配色：点击底部的彩色圆点。
- 开机启动：打开底部“开机启动”开关。
- 隐藏窗口：从 Dock 退出时，只会隐藏前台窗口，菜单栏应用继续运行。
- 完全退出：在详情页右下角更多菜单里选择“彻底退出 Codex Pulse”。

## 数据来源

Codex 会把本机会话记录写入：

```text
~/.codex/sessions
```

Codex Pulse 会扫描这些 `.jsonl` 文件中的 `token_count` 事件，并提取：

- 最新额度使用比例
- 额度重置时间
- Token 总量
- 每日 Token 活动
- 任务时长
- 连续使用天数

为了加快启动速度，应用会在本机 Application Support 目录中保存一份派生统计缓存。缓存只包含统计结果，不会上传到任何地方。

## 隐私说明

Codex Pulse 是本地优先工具：

- 不需要 API Key
- 不调用 OpenAI API
- 不上传 Codex 会话日志
- 不连接任何服务器
- 只读取本机 Codex 会话文件

## 常见问题

### 为什么没有显示数据？

请确认你已经在本机运行过 Codex，并且 `~/.codex/sessions` 目录下有 `.jsonl` 会话文件。

### 为什么第一次统计会慢一点？

第一次生成 Token 统计时需要扫描历史会话文件。生成后会写入本地缓存，下次启动会更快显示。

### Dock 退出后为什么菜单栏还在？

这是设计行为。Dock 退出只隐藏前台窗口，菜单栏监控继续运行。需要完全退出时，请在详情页更多菜单里选择“彻底退出 Codex Pulse”。

### 可以直接下载安装包吗？

可以。请打开 [Releases 页面](https://github.com/wpy0032/codex-pulse/releases)，下载最新的 `Codex-Pulse-v1.0.0.zip`，解压后直接运行 `Codex Pulse.app`。

## 开发

执行 release 构建：

```bash
swift build -c release
```

打包 `.app`：

```bash
./scripts/build-app.sh
```

项目结构：

```text
App/                    应用元数据和图标
Sources/CodexAmount/    Swift 源码
scripts/                构建脚本
```

## 发布说明

Release 中的应用使用 ad-hoc 签名，方便直接下载体验。它没有经过 Apple Developer ID notarize。首次打开如遇到 macOS 安全提示，请在“系统设置 → 隐私与安全性”中允许打开。

## English

Codex Pulse is a native macOS menu bar app for monitoring local Codex usage.

It reads Codex session files from `~/.codex/sessions`, shows your current rate-limit usage in the menu bar, and opens a compact widget-style dashboard with token statistics and activity history.

No API key is required. No network request is made by the app. Your usage data stays on your Mac.

Quick start:

```bash
git clone https://github.com/wpy0032/codex-pulse.git
cd codex-pulse
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open "dist/Codex Pulse.app"
```

## License

MIT
