import SwiftUI

/// 表盘 A · 日晷 Sundial
/// 60 道刻度 + 一条随时间逆时针收缩的习惯色弧线，弧线端点是一颗实心圆点。
public struct SundialClock: View {
    private let remaining: Double
    private let timeText: String
    private let caption: String
    private let mineral: Mineral

    @Environment(\.theme) private var theme

    public init(remaining: Double, timeText: String, caption: String, mineral: Mineral) {
        self.remaining = remaining
        self.timeText = timeText
        self.caption = caption
        self.mineral = mineral
    }

    public var body: some View {
        let tickMajor = theme.textSecondary
        let tickMinor = theme.textTertiary.opacity(0.6)
        let r = max(0, min(1, remaining))
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let arcInset: CGFloat = 26
            let arcRadius = side / 2 - arcInset
            let angle = Angle.degrees(360 * r - 90)
            ZStack {
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let outer = min(size.width, size.height) / 2 - 2
                    for i in 0..<60 {
                        let a = Double(i) / 60 * 2 * .pi - .pi / 2
                        let major = i % 5 == 0
                        let len: CGFloat = major ? 10 : 5
                        var p = Path()
                        p.move(to: CGPoint(x: c.x + cos(a) * (outer - len), y: c.y + sin(a) * (outer - len)))
                        p.addLine(to: CGPoint(x: c.x + cos(a) * outer, y: c.y + sin(a) * outer))
                        ctx.stroke(p, with: .color(major ? tickMajor : tickMinor),
                                   style: StrokeStyle(lineWidth: major ? 1.5 : 1, lineCap: .round))
                    }
                }
                Circle()
                    .stroke(theme.hairline, lineWidth: 1)
                    .padding(arcInset)
                Circle()
                    .trim(from: 0, to: r)
                    .stroke(mineral.pigment, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(arcInset)
                Circle()
                    .fill(mineral.pigment)
                    .frame(width: 9, height: 9)
                    .offset(x: cos(angle.radians) * arcRadius, y: sin(angle.radians) * arcRadius)
                VStack(spacing: 6) {
                    Text(timeText)
                        .font(.dsHero)
                        .foregroundStyle(theme.textPrimary)
                        .contentTransition(.numericText(countsDown: true))
                    Text(caption)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 表盘 B · 流墨 Ink Rise
/// 习惯色从屏幕底部如墨水般缓慢上涨，时间数字被墨水"浸没"的部分变为同色相深墨。
public struct InkRiseClock: View {
    private let level: Double
    private let timeText: String
    private let caption: String
    private let mineral: Mineral

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(level: Double, timeText: String, caption: String, mineral: Mineral) {
        self.level = level
        self.timeText = timeText
        self.caption = caption
        self.mineral = mineral
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let phase = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate * (2 * .pi / 4)
            ZStack {
                theme.canvas
                label(primary: theme.textPrimary, secondary: theme.textSecondary)
                ZStack {
                    mineral.color
                    label(primary: mineral.deep, secondary: mineral.deep.opacity(0.7))
                }
                .mask { WaveFill(level: level, phase: phase, amplitude: reduceMotion ? 0 : 3) }
            }
        }
    }

    private func label(primary: Color, secondary: Color) -> some View {
        VStack(spacing: 10) {
            Text(timeText)
                .font(.dsSerif(size: 92, weight: .regular, optical: .display, monospacedDigits: true))
                .foregroundStyle(primary)
            Text(caption)
                .font(.dsCaption)
                .foregroundStyle(secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
