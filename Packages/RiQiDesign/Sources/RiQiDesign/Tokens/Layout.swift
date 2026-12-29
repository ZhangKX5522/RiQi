import SwiftUI

/// 4pt 网格
nonisolated public enum Space {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let s: CGFloat = 12
    public static let m: CGFloat = 16
    public static let l: CGFloat = 20
    public static let xl: CGFloat = 32
    public static let xxl: CGFloat = 48
}

/// 同心圆角。一律配合 `.continuous` 使用。
nonisolated public enum Radius {
    public static let tile: CGFloat = 3
    public static let tileL: CGFloat = 6
    public static let s: CGFloat = 10
    public static let m: CGFloat = 16
    public static let l: CGFloat = 24
    public static let xl: CGFloat = 32
}

/// 地层（Stratum）—— 今日页的基本单元，通栏、无圆角、无卡片，含本周微砖带。
nonisolated public enum Stratum {
    public static let height: CGFloat = 136
    public static let symbolWidth: CGFloat = 28
}

/// 热力图五级色阶
nonisolated public enum Heat {
    public static func opacity(for amount: Double) -> Double {
        switch amount {
        case ..<0.0001: 0
        case ..<0.34: 0.28
        case ..<0.67: 0.52
        case ..<1: 0.76
        default: 1
        }
    }
}

/// 可复现的伪随机数（纹理、Mock 数据、金缮裂纹都需要"每次一样"的随机）。
nonisolated public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    public mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

/// 0.5pt 发丝线
public struct Hairline: View {
    @Environment(\.theme) private var theme
    private let axis: Axis
    public init(_ axis: Axis = .horizontal) { self.axis = axis }
    public var body: some View {
        Rectangle()
            .fill(theme.hairline)
            .frame(width: axis == .vertical ? 0.5 : nil, height: axis == .horizontal ? 0.5 : nil)
    }
}
