import SwiftUI

/// 45° 斜线纹理 —— 休息 / 假期状态。
public struct Hatch: View {
    private let color: Color
    private let spacing: CGFloat
    private let lineWidth: CGFloat

    public init(color: Color, spacing: CGFloat = 4, lineWidth: CGFloat = 1) {
        self.color = color
        self.spacing = spacing
        self.lineWidth = lineWidth
    }

    public var body: some View {
        let color = color, spacing = spacing, lineWidth = lineWidth
        Canvas { ctx, size in
            var p = Path()
            var x = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += spacing
            }
            ctx.stroke(p, with: .color(color), lineWidth: lineWidth)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 金缮裂纹：一条带细微不规则起伏的线。中断、补卡、破戒都以它来"接住"。
nonisolated public struct KintsugiSeam: Shape {
    public var seed: UInt64
    public var jitter: CGFloat

    public init(seed: UInt64 = 1, jitter: CGFloat = 1.6) {
        self.seed = seed
        self.jitter = jitter
    }

    public func path(in rect: CGRect) -> Path {
        var rng = SeededRandom(seed: seed)
        var p = Path()
        let step: CGFloat = max(6, rect.width / 14)
        var x = rect.minX
        p.move(to: CGPoint(x: x, y: rect.midY))
        while x < rect.maxX {
            x = min(rect.maxX, x + step * CGFloat(0.6 + rng.unit() * 0.8))
            let y = rect.midY + (CGFloat(rng.unit()) * 2 - 1) * jitter
            p.addLine(to: CGPoint(x: x, y: y))
        }
        return p
    }
}

/// 纸张颗粒：3–4% 不透明度的单色噪点，让屏幕有"纸"的触感。
public struct PaperGrain: View {
    @Environment(\.theme) private var theme
    private let opacity: Double

    public init(opacity: Double = 0.035) { self.opacity = opacity }

    public var body: some View {
        let ink = theme.scheme == .dark ? Color.white : Color.black
        let opacity = opacity
        Canvas(rendersAsynchronously: true) { ctx, size in
            var rng = SeededRandom(seed: 2026)
            let count = Int(size.width * size.height / 70)
            var layers = [Path(), Path(), Path()]
            for i in 0..<count {
                let x = rng.unit() * size.width
                let y = rng.unit() * size.height
                let s = rng.unit() < 0.85 ? 0.8 : 1.4
                layers[i % 3].addRect(CGRect(x: x, y: y, width: s, height: s))
            }
            for (i, layer) in layers.enumerated() {
                ctx.fill(layer, with: .color(ink.opacity(opacity * (0.5 + Double(i) * 0.5))))
            }
        }
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
