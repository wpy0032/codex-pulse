---
kind: build_system
name: Swift Package 构建与 macOS App 打包流程
category: build_system
scope:
    - '**'
source_files:
    - Package.swift
    - scripts/build-app.sh
    - App/Info.plist
    - App/AppIcon.icns
---

本项目采用 Swift Package Manager (SPM) 作为唯一构建系统，配合自定义 shell 脚本完成 macOS 菜单栏应用的打包与签名。整体流程如下：

**构建入口与依赖管理**
- `Package.swift` 声明了 swift-tools-version 6.0、最低平台 macOS v14，定义单个可执行目标 `CodexAmount`（源码位于 `Sources/CodexAmount`），并通过 `.swiftLanguageMode(.v5)` 兼容 Swift 5 语法。
- 无外部第三方依赖，仅依赖 Apple 框架（AppKit/Foundation 等）。

**应用打包流程**
- `scripts/build-app.sh` 是核心打包脚本：执行 `swift build -c release` 生成 Release 二进制，随后手动组装 `.app` Bundle 结构（`Contents/MacOS/CodexAmount`、`Contents/Resources/AppIcon.icns`、`Contents/Info.plist`），并使用 `codesign --force --deep --sign -` 进行本地代码签名。
- 打包产物输出到 `dist/Codex Pulse.app`。

**应用元数据**
- `App/Info.plist` 定义了 Bundle 标识 `com.shez.codexamount`、显示名 `Codex Pulse`、版本号 `1.0.0`、最低系统版本 `14.0` 等关键属性。
- `App/Icon.iconset/` 包含多分辨率 PNG 图标资源，`App/AppIcon.icns` 为 macOS 应用图标。

**测试与发布**
- `Tests/CodexAmountTests/` 目录存在但为空，当前未配置单元测试。
- `releases/` 目录存放已发布的 zip 包（如 `Codex-Pulse-v1.0.0.zip`），表明通过手动归档方式分发。

**约束与约定**
- 构建环境要求：macOS 14+、Xcode Command Line Tools（提供 `swift`、`codesign` 命令）。
- 无 CI/CD 配置文件（`.github/workflows`、`Makefile`、`Dockerfile` 等均不存在），构建完全依赖本地执行脚本。
- `.gitignore` 中排除了 Xcode 用户数据（`*.xcworkspace/xcuserdata/`、`*.xcodeproj/xcuserdata/`），但未使用 Xcode 工程文件，说明项目以纯 SPM 方式开发。