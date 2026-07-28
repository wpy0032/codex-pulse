---
kind: configuration_system
name: 配置系统 — macOS 应用内嵌配置与本地文件读取
category: configuration_system
scope:
    - '**'
source_files:
    - App/Info.plist
    - Package.swift
    - Sources/CodexAmount/CodexUsageReader.swift
    - Sources/CodexAmount/UsageStore.swift
    - Sources/CodexAmount/CodexAmountApp.swift
---

本仓库未采用集中式配置文件（如 .yaml、.toml、.env）或外部配置框架，而是将配置以**硬编码常量 + 文件系统路径 + Apple 平台原生机制**的方式内嵌在 Swift 代码中，属于轻量级、平台原生的配置模式。

1. **应用元数据与打包配置**
   - `App/Info.plist`：通过 Apple PropertyList 定义 Bundle 标识符、显示名称、版本号、最低系统版本等应用级元数据，是唯一的“清单式”配置来源。
   - `Package.swift`：Swift Package 仅声明目标平台（macOS 14+）、语言模式（Swift 5）和可执行产物，不包含运行时配置项。

2. **运行时路径与数据位置**
   - Codex 会话 JSONL 文件路径硬编码为 `~/ .codex/sessions`（见 `CodexUsageReader.init` 默认参数），应用通过扫描该目录下的 `.jsonl` 文件获取用量数据。
   - 统计数据缓存写入 `~/Library/Application Support/Codex Pulse/usage-statistics.json`（见 `UsageStore.statisticsCacheURL`），使用 `FileManager.applicationSupportDirectory` 定位。
   - 所有路径均通过 `FileManager.default` 动态拼接，无外部配置文件加载逻辑。

3. **用户偏好与开机自启**
   - 开机启动开关通过 `ServiceManagement.SMAppService.mainApp` 直接调用系统 API 注册/注销，状态通过 `status == .enabled` 读取，不依赖 UserDefaults 或自定义 plist。
   - Settings 页面（`CodexAmountApp.Settings { EmptyView() }`）当前为空占位，未实现持久化设置项。

4. **解码器与格式约定**
   - 自定义 `JSONDecoder.codex` 使用 snake_case 键转换及 ISO8601 时间戳解析（支持带毫秒与不带毫秒两种格式），这是应用与 Codex 输出格式的隐式契约。

**约束与约定**
- 应用假设 Codex 会话目录始终位于用户家目录下的 `.codex/sessions`，若不存在则抛出 `sessionsFolderMissing` 错误。
- 缓存写入失败被静默忽略（best-effort），不影响主流程。
- 不支持环境变量注入、远程配置或热重载；所有行为由编译期常量与系统 API 决定。