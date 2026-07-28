---
kind: dependency_management
name: Swift Package 依赖管理（无第三方依赖）
category: dependency_management
scope:
    - '**'
source_files:
    - Package.swift
    - .gitignore
    - scripts/build-app.sh
---

本仓库采用 Swift Package Manager (SPM) 作为唯一的依赖管理系统，但项目本身**未声明任何第三方依赖**，属于纯标准库 + SwiftUI 的 macOS 菜单栏应用。

**使用的系统与工具：**
- 顶层 `Package.swift` 使用 `swift-tools-version: 6.0`，目标平台为 `.macOS(.v14)`，仅定义一个可执行 target `CodexAmount`，指向 `Sources/CodexAmount`。
- 构建产物与缓存目录 `.build/` 被 `.gitignore` 忽略，不纳入版本控制。
- 通过自定义脚本 `scripts/build-app.sh` 执行 `swift build -c release` 并打包为 `.app`，同时使用 `codesign --force --deep --sign -` 进行 ad-hoc 签名。

**关键文件与约定：**
- `Package.swift`：唯一依赖声明入口，当前无任何 `dependencies` 字段，表明所有功能均基于 Apple 官方框架（SwiftUI、Foundation 等）实现。
- `.gitignore`：显式忽略 `.build/`、`dist/`、`releases/`、`DerivedData/` 等 SPM/Xcode 生成物。
- `scripts/build-app.sh`：封装构建流程，从 `.build/release/CodexAmount` 拷贝二进制到 `.app/Contents/MacOS/`，并复制 `Info.plist` 与图标资源。

**架构与约束：**
- 无 vendoring、无私有仓库配置、无锁文件（如 `Package.resolved`），因为不存在外部依赖需要锁定。
- 依赖更新策略等同于升级 Xcode/命令行工具以支持更高 swift-tools-version，无需运行 `swift package update`。
- 发布产物为 ad-hoc 签名的独立 `.app`，用户可直接下载运行，无需安装 Xcode 或 SPM。