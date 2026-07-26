// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "CodexAmount",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "CodexAmount", targets: ["CodexAmount"])
    ],
    targets: [
        .executableTarget(
            name: "CodexAmount",
            path: "Sources/CodexAmount",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
