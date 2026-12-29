import SwiftUI

/// 墨的形状。`amount` 可动画。
nonisolated public struct InkMaskShape: Shape {
    public enum Mode: Sendable, Equatable {
        /// 从左向右晕开（量化、清单、戒除）
        case leading
        /// 从底部上涨（流墨计时）
        case bottom
        /// 从触点向外注满（普通打卡）
        case radial
    }

    public var mode: Mode
    public var amount: Double
    public var origin: UnitPoint

    public init(mode: Mode, amount: Double, origin: UnitPoint = .center) {
        self.mode = mode
        self.amount = amount
        self.origin = origin
    }

    public var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }

    public func path(in rect: CGRect) -> Path {
        let a = max(0, min(1, amount))
        switch mode {
        case .leading:
            return Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width * a, height: rect.height))
        case .bottom:
            return Path(CGRect(x: rect.minX, y: rect.maxY - rect.height * a, width: rect.width, height: rect.height * a))
        case .radial:
            let c = CGPoint(x: rect.minX + rect.width * origin.x, y: rect.minY + rect.height * origin.y)
            let corners = [
                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)
            ]
            let reach = corners.map { hypot($0.x - c.x, $0.y - c.y) }.max() ?? 0
            let r = reach * a
            return Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
    }
}

/// 「浸没」—— 日砌最核心的视觉手法。
///
/// 同一份内容绘制两次：`base` 是纸上的样子，`ink` 是被颜色浸没后的样子。
/// 墨水的边界扫过时，文字会从墨色变成同色相深墨，像被墨水淹没一样。
/// 地层、流墨计时器、分享海报都基于它。
public struct Submerged<Base: View, Ink: View>: View {
    private let mode: InkMaskShape.Mode
    private let amount: Double
    private let origin: UnitPoint
    private let base: Base
    private let ink: Ink

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ mode: InkMaskShape.Mode, amount: Double, origin: UnitPoint = .center,
                @ViewBuilder base: () -> Base, @ViewBuilder ink: () -> Ink) {
        self.mode = mode
        self.amount = amount
        self.origin = origin
        self.base = base()
        self.ink = ink()
    }

    public var body: some View {
        base.overlay {
            if reduceMotion && mode == .radial {
                ink
                    .opacity(amount > 0.5 ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: amount > 0.5)
                    .allowsHitTesting(false)
            } else {
                ink
                    .mask { InkMaskShape(mode: mode, amount: amount, origin: origin) }
                    .allowsHitTesting(false)
            }
        }
    }
}

/// 带波面的液体形状（流墨计时器）。
nonisolated public struct WaveFill: Shape {
    public var level: Double
    public var phase: Double
    public var amplitude: CGFloat
    public var wavelength: CGFloat

    public init(level: Double, phase: Double, amplitude: CGFloat = 4, wavelength: CGFloat = 240) {
        self.level = level
        self.phase = phase
        self.amplitude = amplitude
        self.wavelength = wavelength
    }

    public var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    public func path(in rect: CGRect) -> Path {
        let l = max(0, min(1, level))
        guard l > 0 else { return Path() }
        if l >= 1 { return Path(rect) }
        let baseY = rect.maxY - rect.height * l
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX + 4 {
            let y = baseY + amplitude * sin((x / wavelength) * 2 * .pi + phase)
            p.addLine(to: CGPoint(x: x, y: y))
            x += 4
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
