---
kind: frontend_style
name: Liquid Glass 设计系统与 CSS 变量主题体系
category: frontend_style
scope:
    - '**'
source_files:
    - prototype/styles.css
    - prototype/index.html
    - prototype/app.js
---

本仓库的前端样式集中在 `prototype/` 目录，采用纯 HTML + CSS + JS 的 Liquid Glass 设计风格，模拟 macOS 菜单栏弹出面板，作为 Swift SwiftUI 实现的视觉原型。核心设计系统如下：

**1. 设计系统架构**
- 所有视觉决策通过 CSS 自定义属性（CSS Variables）在 `:root` 和 `.dark` 中集中管理，形成完整的设计令牌层，便于 1:1 翻译成 SwiftUI。
- 字体系统使用 `-apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text"` 等 Apple 原生字体栈，字号阶梯对应 iOS Dynamic Type（caption2 到 large）。
- 圆角、间距、玻璃材质参数均通过命名语义化的 token 管理（如 `--radius-s/m/l/xl/capsule`、`--space-1~6`、`--glass-blur: 42px`）。

**2. 主题与暗色模式**
- 通过 `<body class="dark">` 切换主题，`.dark` 选择器覆盖所有语义化颜色变量。
- 颜色系统基于 RGB 三元组（如 `--accent: 0 122 255`），配合 `rgba(var(--xxx) / var(--alpha))` 实现透明度控制。
- 标签文本使用三级透明度层级：`--label-alpha-1 (0.88)`、`--label-alpha-2 (0.55)`、`--label-alpha-3 (0.32)`。

**3. 组件样式规范**
- 玻璃卡片（`.card`）统一使用 `backdrop-filter: blur(42px) saturate(1.9)` 实现 Liquid Glass 效果。
- 面板（`.panel`）为弹出式容器，固定 400px 宽度，带圆角、阴影和高光边框。
- Agent 列表行（`.agent-row`）使用 hover/active 状态反馈，分隔线通过伪元素实现。
- 分段控件（`.segmented`）模仿 iOS Segmented Control，选中态有背景高光和阴影。
- 开关（`.switch`）为纯 CSS 实现的 iOS 风格 toggle，带弹簧动画。

**4. 动效与交互**
- 统一缓动函数 `--ease-spring: cubic-bezier(0.32, 0.72, 0, 1)` 和时长 `--dur: 0.42s`。
- 环形进度通过 SVG stroke-dasharray 动态计算，颜色根据百分比自动映射到 ok/warn/danger。
- 页面切换通过 `data-page` 属性和 `translateX` 变换实现横向滑动。

**5. 品牌色彩系统**
- 每个 Agent 有独立品牌色变量（`--brand-codex`, `--brand-claude`, `--brand-gemini` 等），用于图标背景和热力图着色。
- 语义色系统：`--accent`（主色）、`--ok`（成功）、`--warn`（警告）、`--danger`（危险）。

**6. 约束与约定**
- 所有颜色值必须通过 CSS 变量引用，禁止硬编码 RGB 值。
- 间距遵循 4px 基准单位（`--space-1 = 4px`）的倍数。
- 组件类名采用 BEM 风格前缀（如 `.agent-row`、`.agent-icon`、`.agent-main`）。
- 响应式通过 `font-variant-numeric: tabular-nums` 保证数字对齐，未使用媒体查询断点。