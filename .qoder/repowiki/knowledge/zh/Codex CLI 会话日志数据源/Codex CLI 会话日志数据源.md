---
kind: external_dependency
name: Codex CLI 会话日志数据源
slug: codex
category: external_dependency
category_hints:
    - sdk_real_api
scope:
    - '**'
source_files:
    - Sources/CodexAmount/CodexUsageReader.swift
    - Sources/CodexAmount/UsageModels.swift
---

### 角色
本机 Codex CLI 是唯一的用量数据来源。应用直接扫描 `~/.codex/sessions` 目录下的 `.jsonl` 会话文件，解析其中的 `token_count` 事件来提取额度窗口、Token 统计与活动热力图。

### 集成方式
- 数据路径：`~/.codex/sessions/*.jsonl`
- 解析字段：`event_msg` → `payload.type == "token_count"`，从中读取 `rateLimits`（primary/secondary/individualLimit 三个 WindowPayload）、`info.totalTokenUsage`、`credits` 等
- 时间戳格式：ISO8601（含小数秒），由自定义 `JSONDecoder.codex` 解码
- 轮询策略：30 秒 Timer 刷新，首次启动延迟 1.2s 后强制加载完整统计

### 关键约束
- 仅本地读取，不调用任何外部 API，不上传数据
- 其他 agent（Claude Code、Gemini CLI、Copilot、Cursor、OpenCode、Qoder、WorkBuddy）在本机无统一日志格式，需按各自目录结构分别适配
- 非 Codex 的 agent 没有原生额度百分比，只能通过「估算」模式（滚动窗口用量 ÷ 用户手动设置的订阅档位限额）展示