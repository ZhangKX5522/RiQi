import SwiftUI

/// 中性色主题：纸 · 墨 · 夜。三套外观共享同一组语义 Token。
nonisolated public struct Theme: Equatable, Sendable {
    public let id: String
    public let scheme: ColorScheme
    /// 页面底色（也是地层未被浸没时的颜色）
    public let canvas: Color
    public let surface: Color
    public let elevated: Color
    public let sunken: Color
    public let hairline: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let textTertiary: Color
    /// 热力图 / 砖块的空态
    public let heatEmpty: Color

    public init(id: String, scheme: ColorScheme, canvas: Color, surface: Color, elevated: Color,
                sunken: Color, hairline: Color, textPrimary: Color, textSecondary: Color,
                textTertiary: Color, heatEmpty: Color) {
        self.id = id
        self.scheme = scheme
        self.canvas = canvas
        self.surface = surface
        self.elevated = elevated
        self.sunken = sunken
        self.hairline = hairline
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.textTertiary = textTertiary
        self.heatEmpty = heatEmpty
    }

    public static func == (lhs: Theme, rhs: Theme) -> Bool { lhs.id == rhs.id }
}

public extension Theme {
    /// 纸 · 暖白浅色
    nonisolated static let paper = Theme(
        id: "paper", scheme: .light,
        canvas: Color(hex: 0xF6F5F1), surface: Color(hex: 0xFFFFFF), elevated: Color(hex: 0xFFFFFF),
        sunken: Color(hex: 0xEDEBE6), hairline: Color(hex: 0xE3E1DB),
        textPrimary: Color(hex: 0x1C1B19), textSecondary: Color(hex: 0x6B6862),
        textTertiary: Color(hex: 0xA3A09A), heatEmpty: Color(hex: 0xEAE8E2)
    )

    /// 墨 · 暖黑深色
    nonisolated static let ink = Theme(
        id: "ink", scheme: .dark,
        canvas: Color(hex: 0x141413), surface: Color(hex: 0x1D1C1A), elevated: Color(hex: 0x262522),
        sunken: Color(hex: 0x0F0F0E), hairline: Color(hex: 0x2D2C29),
        textPrimary: Color(hex: 0xF2F0EB), textSecondary: Color(hex: 0x9C9890),
        textTertiary: Color(hex: 0x5F5C57), heatEmpty: Color(hex: 0x252421)
    )

    /// 夜 · OLED 纯黑。靠 hairline 而非明度差建立层级。
    nonisolated static let void = Theme(
        id: "void", scheme: .dark,
        canvas: Color(hex: 0x000000), surface: Color(hex: 0x0D0D0C), elevated: Color(hex: 0x171716),
        sunken: Color(hex: 0x000000), hairline: Color(hex: 0x1F1E1C),
        textPrimary: Color(hex: 0xEDEBE6), textSecondary: Color(hex: 0x8E8A83),
        textTertiary: Color(hex: 0x4E4C48), heatEmpty: Color(hex: 0x151514)
    )
}

/// 用户外观偏好。
nonisolated public enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case system, paper, ink, void

    public static let storageKey = "riqi.appearance"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: "随系统"
        case .paper: "纸"
        case .ink: "墨"
        case .void: "夜"
        }
    }

    public var subtitle: String {
        switch self {
        case .system: "跟随 iOS 外观"
        case .paper: "暖白 · 浅色"
        case .ink: "暖墨 · 深色"
        case .void: "纯黑 · OLED"
        }
    }

    public func theme(for scheme: ColorScheme) -> Theme {
        switch self {
        case .system: scheme == .dark ? .ink : .paper
        case .paper: .paper
        case .ink: .ink
        case .void: .void
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .paper: .light
        case .ink, .void: .dark
        }
    }
}

public extension EnvironmentValues {
    @Entry var theme: Theme = .paper
}

private struct ThemeRoot: ViewModifier {
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .environment(\.theme, appearance.theme(for: scheme))
            .preferredColorScheme(appearance.colorScheme)
            .tint(appearance.theme(for: scheme).textPrimary)
    }
}

public extension View {
    /// 在 App 根视图与每个 Sheet / FullScreenCover 的根上调用，注入当前主题。
    func dsThemeRoot() -> some View { modifier(ThemeRoot()) }
}
