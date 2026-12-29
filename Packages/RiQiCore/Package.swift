// swift-tools-version: 6.2
import PackageDescription

/// 日砌 · Core Domain, SwiftData Persistence, Analytics & Backup
/// 无 UIKit 依赖，可直接在 macOS 运行单元测试，同时被 iOS App 与 WidgetKit 扩展共享。
let package = Package(
    name: "RiQiCore",
    platforms: [
        .iOS("26.0"),
        .macOS("26.0")
    ],
    products: [
        .library(name: "RiQiCore", targets: ["RiQiCore"])
    ],
    targets: [
        .target(
            name: "RiQiCore",
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ]
        ),
        .testTarget(
            name: "RiQiCoreTests",
            dependencies: ["RiQiCore"],
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ]
        )
    ]
)
