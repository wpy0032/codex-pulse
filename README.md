# Agent Pulse

Agent Pulse 是一个原生 macOS 菜单栏应用，统一查看本机 AI Agent 的用量、余额与运行状态。

目前支持 **Codex**、**Qoder**、**WorkBuddy (CodeBuddy)** 三个 Agent——仅展示本机实际检测到的，未安装的自动隐藏。

![Agent Pulse 效果图](docs/images/agent-pulse-preview.png)

## 最新版本

当前版本为 **1.0.4**。不想自行构建时，可直接下载 [Agent-Pulse-v1.0.4.zip](https://github.com/wpy0032/agent-pulse/releases/tag/v1.0.4)，解压后将 `Agent Pulse.app` 拖入「应用程序」文件夹即可。

## 功能特点

- **多 Agent 统一监控**：一个面板查看所有 Agent 用量
- **真实数据**：
  - Codex：通过本机 Codex App Server 读取官方额度与累计 Token；短暂失败时展示最近一次官方缓存，再回退到带明确标识的本地会话参考
  - Qoder：本地解密 `state.vscdb`（safeStorage + 钥匙串），读取套餐 + 资源包额度
  - WorkBuddy：实时调用 CodeBuddy 云端接口获取积分余额
- **菜单栏常驻**：固定宽度环形图标 + 百分比/余额，随数值变色（绿 → 橙 → 红）
- **Liquid Glass UI**：NSVisualEffectView 毛玻璃背景，深/浅色自动适配
- **额度告警通知**：仅使用官方实时数据或可靠的本地 Agent 数据，备用快照不会误触发告警
- **独立实时刷新**：各 Agent 独立更新，联网来源变慢不会阻塞 Codex 本地用量
- **设置**：菜单栏显示模式、自动刷新间隔、开机启动、告警通知、配色切换
- **数据源可视化**：设置页展示每个 Agent 的数据来源路径 + 订阅档位（自动识别）
- **本地优先**：Qoder 完全本地读取；Codex 通过本机已登录的官方 App Server 获取额度，Agent Pulse 不保存或上传登录凭据

## 系统要求

- macOS 14 (Sonoma) 或更高版本
- Xcode Command Line Tools
- 本机至少安装并运行过以下任一 Agent：Codex / Qoder / WorkBuddy

```bash
xcode-select --install
```

## 安装

### 从源码构建

```bash
git clone https://github.com/wpy0032/agent-pulse.git
cd agent-pulse
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open "dist/Agent Pulse.app"
```

构建产物在 `dist/Agent Pulse.app`，可拖入"应用程序"文件夹长期使用。

> 首次打开如遇 macOS 安全提示，前往「系统设置 → 隐私与安全性」允许打开。

## 使用方法

- **查看用量**：看菜单栏环形图标 + 百分比/余额
- **打开面板**：点击菜单栏图标
- **查看具体明细**：点击 Codex、Qoder 或 WorkBuddy 所在行，进入详情页查看额度窗口、Token/积分、重置时间、来源和更新时间
- **切换显示**：设置页选择「最紧张额度 / 仅 Codex / 仅 Qoder / 仅 WorkBuddy」
- **手动刷新**：面板右上角刷新按钮；每次打开面板也会自动刷新
- **退出**：面板底部「退出」或 Cmd+Q

Codex 详情页优先显示官方累计 Token、日峰值、当前会话 Token 和官方额度百分比。若官方服务暂时没有响应，会显示最近一次官方缓存；没有缓存时显示带「备用数据」标识的本地会话参考，并在恢复后自动替换。

## 数据来源

| Agent | 来源 | 联网 |
|---|---|---|
| Codex | 本机 Codex App Server 的 `account/rateLimits/read` + `account/usage/read`；失败时按“官方缓存 → 本地 JSONL”降级 | 由 Codex 官方服务决定 |
| Qoder | `~/Library/Application Support/Qoder/User/globalStorage/state.vscdb`（safeStorage 加密，经钥匙串解密） | 否 |
| WorkBuddy | `POST https://www.codebuddy.cn/v2/billing/meter/get-user-resource`（Token 从本地日志解析） | 是 |

## 项目结构

```text
App/                          应用图标 + Info.plist
Sources/CodexAmount/
  AgentUsage.swift            统一数据模型 + AgentUsageReader 协议
  CodexOfficialUsageReader.swift  Codex 官方额度 + 累计 Token 读取器
  CodexUsageReader.swift      Codex JSONL 解析器
  CodexAgentReader.swift      Codex → AgentUsage 适配器
  QoderUsageReader.swift      Qoder safeStorage 解密 + 额度读取
  WorkBuddyUsageReader.swift  WorkBuddy 云端接口 + Token 解析
  SafeStorage.swift           钥匙串 + PBKDF2 + AES 解密工具
  SQLiteReader.swift          只读 SQLite 查询工具
  UsageStore.swift            多 Reader 聚合 + 刷新 + 告警
  UsageView.swift             SwiftUI Liquid Glass UI
  CodexAmountApp.swift        App 入口 + 菜单栏 + 窗口管理
  UsageModels.swift           Codex 专用解析模型（保留兼容）
scripts/build-app.sh          一键打包脚本
prototype/                    HTML 高保真原型（开发参考）
```

## 隐私说明

- Codex：由本机 Codex App Server 使用已有登录态请求官方额度；Agent Pulse 不读取或保存登录 Token
- Qoder：完全本地读取，不联网
- WorkBuddy 余额：需联网调用 CodeBuddy 接口（使用本地已登录 Token，不额外采集凭据）
- 不上传任何会话日志 / Token 数据
- 不需要 API Key

## License

MIT
