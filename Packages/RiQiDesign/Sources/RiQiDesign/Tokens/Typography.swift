import CoreText
import SwiftUI
import UIKit

/// 注册并构建 Anthropic Serif Web（拉丁 / 数字）+ Noto Serif SC（思源宋体中文）级联字体。
///
/// - `AnthropicSerifWeb.ttf` 内嵌于 `RiQiDesign`（498 KB），App 与小组件共享。
/// - `NotoSerifSC.ttf` 内嵌于主 App 资源中，主 App 内优先按等重级联至 `NotoSerifSC-Medium / SemiBold / Bold`；
///   在小组件等低内存扩展进程中自动回退至系统 `PingFangSC-Medium / SemiBold`，零内存风险。
nonisolated public enum RiQiFonts {
    private static let registered: Bool = {
        if let url = Bundle.module.url(forResource: "AnthropicSerifWeb", withExtension: "ttf")
            ?? Bundle.module.url(forResource: "AnthropicSerifWeb", withExtension: "ttf", subdirectory: "Fonts") {
            var error: Unmanaged<CFError>?
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        }
        // 主 App 资源或 Catalyst Bundle 中注册 Noto Serif SC 可变字体
        if let notoURL = Bundle.main.url(forResource: "NotoSerifSC", withExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: "NotoSerifSC", withExtension: "ttf") {
            var error: Unmanaged<CFError>?
            CTFontManagerRegisterFontsForURL(notoURL as CFURL, .process, &error)
        }
        return true
    }()

    public static func registerIfNeeded() {
        _ = registered
    }

    public enum Optical {
        case display
        case text
    }

    public enum Weight {
        case regular
        case medium
        case semibold
        case bold

        fileprivate func postScriptName(_ optical: Optical) -> String {
            let prefix = optical == .display ? "AnthropicSerifWebWeb-Display" : "AnthropicSerifWebWeb-Text"
            switch self {
            case .regular: return prefix + "Regular"
            case .medium: return prefix + "Medium"
            case .semibold: return prefix + "Semibold"
            case .bold: return prefix + "Bold"
            }
        }

        /// Noto Serif SC 思源宋体对应粗细（宋体的横画偏细，整体上提半级至 Medium/SemiBold/Bold 保证屏幕阅读锐利）。
        fileprivate var notoCJKName: String {
            switch self {
            case .regular: return "NotoSerifSC-Medium"
            case .medium: return "NotoSerifSC-Medium"
            case .semibold: return "NotoSerifSC-SemiBold"
            case .bold: return "NotoSerifSC-Bold"
            }
        }

        fileprivate var pingFangFallbackName: String {
            switch self {
            case .regular: return "PingFangSC-Regular"
            case .medium: return "PingFangSC-Medium"
            case .semibold, .bold: return "PingFangSC-Semibold"
            }
        }

        fileprivate var uiWeight: UIFont.Weight {
            switch self {
            case .regular: return .regular
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            }
        }
    }

    public static func uiFont(
        size: CGFloat,
        weight: Weight,
        optical: Optical = .text,
        textStyle: UIFont.TextStyle? = nil,
        monospacedDigits: Bool = false
    ) -> UIFont {
        _ = registered
        let basePS = weight.postScriptName(optical)
        var cascade: [UIFontDescriptor] = []
        if UIFont(name: weight.notoCJKName, size: size) != nil {
            cascade.append(UIFontDescriptor(name: weight.notoCJKName, size: size))
        }
        cascade.append(UIFontDescriptor(name: weight.pingFangFallbackName, size: size))

        var attrs: [UIFontDescriptor.AttributeName: Any] = [
            .name: basePS,
            UIFontDescriptor.AttributeName(rawValue: kCTFontCascadeListAttribute as String): cascade
        ]
        if monospacedDigits {
            attrs[.featureSettings] = [[
                UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector
            ]]
        }

        let descriptor = UIFontDescriptor(fontAttributes: attrs)
        let rawFont: UIFont
        if UIFont(name: basePS, size: size) != nil {
            rawFont = UIFont(descriptor: descriptor, size: size)
        } else if UIFont(name: weight.notoCJKName, size: size) != nil {
            rawFont = UIFont(name: weight.notoCJKName, size: size)!
        } else {
            rawFont = UIFont.systemFont(ofSize: size, weight: weight.uiWeight)
        }

        if let textStyle {
            return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: rawFont)
        }
        return rawFont
    }

    public static func font(
        size: CGFloat,
        weight: Weight = .medium,
        optical: Optical = .text,
        textStyle: UIFont.TextStyle? = nil,
        monospacedDigits: Bool = false
    ) -> Font {
        let base = Font(uiFont(
            size: size,
            weight: weight,
            optical: optical,
            textStyle: textStyle,
            monospacedDigits: monospacedDigits
        ))
        return monospacedDigits ? base.monospacedDigit() : base
    }
}

/// 统一字阶：Anthropic Serif Web（拉丁与数字）+ Noto Serif SC（思源宋体中文）。
nonisolated public extension Font {
    static func dsSerif(
        size: CGFloat,
        weight: RiQiFonts.Weight = .medium,
        optical: RiQiFonts.Optical = .text,
        monospacedDigits: Bool = false
    ) -> Font {
        RiQiFonts.font(size: size, weight: weight, optical: optical, monospacedDigits: monospacedDigits)
    }

    /// 计时器、详情页大数字
    static let dsHero = RiQiFonts.font(size: 64, weight: .medium, optical: .display, monospacedDigits: true)
    /// 习惯档案页的连续天数
    static let dsHeroXL = RiQiFonts.font(size: 112, weight: .regular, optical: .display, monospacedDigits: true)
    /// 今日页日期
    static let dsDate = RiQiFonts.font(size: 34, weight: .semibold, optical: .display, textStyle: .largeTitle)
    /// 档案页 / Sheet 标题
    static let dsDisplay = RiQiFonts.font(size: 28, weight: .semibold, optical: .display, textStyle: .title1)
    static let dsTitle = RiQiFonts.font(size: 28, weight: .bold, optical: .display, textStyle: .title1)
    static let dsSection = RiQiFonts.font(size: 20, weight: .semibold, optical: .text, textStyle: .title3)
    /// 地层上的习惯名
    static let dsBand = RiQiFonts.font(size: 21, weight: .semibold, optical: .text, textStyle: .title2)
    static let dsBody = RiQiFonts.font(size: 16, weight: .medium, optical: .text, textStyle: .body)
    static let dsHabit = RiQiFonts.font(size: 17, weight: .semibold, optical: .text, textStyle: .body)
    /// 日记与古诗词正文
    static let dsJournal = RiQiFonts.font(size: 17, weight: .medium, optical: .text, textStyle: .body)
    static let dsNumeric = RiQiFonts.font(size: 17, weight: .semibold, optical: .text, textStyle: .body, monospacedDigits: true)
    static let dsNumericL = RiQiFonts.font(size: 31, weight: .medium, optical: .display, textStyle: .largeTitle, monospacedDigits: true)
    static let dsCaption = RiQiFonts.font(size: 13, weight: .medium, optical: .text, textStyle: .footnote)
    static let dsMicro = RiQiFonts.font(size: 11, weight: .semibold, optical: .text, textStyle: .caption2)
}

/// 全大写、宽字距的微型标签（时段、区块名、坐标轴）。
public struct MicroLabel: View {
    private let text: String
    private let color: Color?
    @Environment(\.theme) private var theme

    public init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }

    public var body: some View {
        Text(text)
            .font(.dsMicro)
            .tracking(1.2)
            .textCase(.uppercase)
            .foregroundStyle(color ?? theme.textTertiary)
    }
}
