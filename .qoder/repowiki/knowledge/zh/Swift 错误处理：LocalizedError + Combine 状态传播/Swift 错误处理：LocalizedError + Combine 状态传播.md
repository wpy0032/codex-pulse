---
kind: error_handling
name: Swift 错误处理：LocalizedError + Combine 状态传播
category: error_handling
scope:
    - '**'
source_files:
    - Sources/CodexAmount/UsageModels.swift
    - Sources/CodexAmount/CodexUsageReader.swift
    - Sources/CodexAmount/UsageStore.swift
    - Sources/CodexAmount/CodexAmountApp.swift
---

该仓库采用 Swift 原生错误处理机制，以 `LocalizedError` 枚举定义业务错误，并通过 Combine 的 `@Published` 将错误信息从底层读取层向 UI 层单向传播，最终在菜单栏和详情面板中以用户可读文案呈现。

**1. 错误类型定义**
- 核心错误集中在 `UsageModels.swift` 中的 `UsageReaderError` 枚举，实现 `LocalizedError` 协议，提供三种语义化错误：`sessionsFolderMissing`（会话目录缺失）、`noSessionFiles`（无会话文件）、`noUsageRecord`（无用量记录），每种均返回中文 `errorDescription` 供 UI 直接展示。
- 其他 I/O 错误（如 JSON 解码、文件读写）通过 `try?` 静默降级或抛出标准 `DecodingError.dataCorruptedError`，不单独建模。

**2. 错误传播路径**
- `CodexUsageReader.latestUsage()` 使用 `throws` 向上抛出 `UsageReaderError`。
- `UsageStore.refresh()` 在 `Task.detached` 中调用并 `do/catch` 捕获，将错误转换为 `errorMessage: String?` 发布到 `@Published` 属性。
- `AppDelegate.updateStatusItem()` 订阅 `store.$errorMessage`，根据是否为 nil 切换状态栏图标（成功/加载中/失败）与 tooltip 文案。
- `UsageView` 同样消费 `errorMessage` 在界面中显示错误提示。

**3. 容错与降级策略**
- 统计缓存写入失败被忽略（`saveCachedStatistics` 中 catch 空实现），保证主流程不受影响。
- JSONL 解析失败行通过 `try?` 跳过，仅丢弃单条无效记录。
- 开机自启设置失败时，错误文案存入 `launchAtLoginError` 而非中断操作。

**4. UI 错误呈现约定**
- 状态栏：错误时显示 `exclamationmark.circle` 系统图标，标题为 `—`，tooltip 提示“暂不可用，点击查看详情”。
- 详情面板：直接渲染 `errorMessage` 字符串。
- 所有错误文案均为本地化中文，无需额外 i18n 层。

**5. 未使用的模式**
- 未发现 `panic/recover` 使用。
- 无全局错误中间件或统一错误码体系。
- 测试目录 `Tests/CodexAmountTests/` 存在但未包含错误用例。