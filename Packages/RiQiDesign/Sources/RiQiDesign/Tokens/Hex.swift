import SwiftUI
import UIKit

/// 颜色构造工具。全部 `nonisolated`，因为 UIKit 的 dynamicProvider 可能在任意线程回调。
nonisolated public enum Hex {
    public static func uiColor(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// 随系统外观切换的动态色；开启「增强对比度」时自动加深 12%（设计指南 §12）。
    public static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let base = uiColor(isDark ? dark : light)
            guard traits.accessibilityContrast == .high else { return base }
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            base.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let adjustedB = isDark ? min(1, b * 1.08) : max(0, b * 0.88)
            return UIColor(hue: h, saturation: min(1, s * 1.08), brightness: adjustedB, alpha: a)
        }
    }

    /// 同色相「深墨」：用于被颜色浸没后的文字（同色系单色调，代替刺眼的白字）。
    public static func deep(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let base = uiColor(isDark ? dark : light)
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            base.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            let factor: CGFloat = traits.accessibilityContrast == .high ? 0.22 : 0.32
            return UIColor(hue: h, saturation: min(1, s * 1.2), brightness: b * factor, alpha: 1)
        }
    }
}

public extension Color {
    nonisolated init(hex: UInt32, opacity: Double = 1) {
        self.init(uiColor: Hex.uiColor(hex, alpha: opacity))
    }

    nonisolated init(light: UInt32, dark: UInt32) {
        self.init(uiColor: Hex.dynamic(light: light, dark: dark))
    }

    /// 金缮金 —— 全 App 唯一的签名色。只用于：完美日、补卡 / 假期 / 破戒的金线、最佳纪录刷新、海报印章。
    nonisolated static let dsGold = Color(light: 0xB8914A, dark: 0xD2AE66)

    /// 破坏性语义色（设计指南 §2.6）—— 仅用于"删除习惯"等真正破坏性操作，绝不用于未完成状态。
    nonisolated static let dsDestructive = Color(light: 0xB5574A, dark: 0xCF7466)
}
