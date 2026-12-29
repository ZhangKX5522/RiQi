// swift-tools-version: 6.2
import PackageDescription

/// 日砌 · Design System
/// 所有视觉 Token、触感词汇、Anthropic Serif Web 字体与签名组件都在这里。App 与 Widget 共享同一份美学来源。
let package = Package(
    name: "RiQiDesign",
    platforms: [.iOS("26.0")],
    products: [
        .library(name: "RiQiDesign", targets: ["RiQiDesign"])
    ],
    targets: [
        .target(
            name: "RiQiDesign",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ]
        )
    ]
)
