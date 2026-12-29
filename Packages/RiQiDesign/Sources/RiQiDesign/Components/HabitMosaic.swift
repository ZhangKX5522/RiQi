import SwiftUI

nonisolated public struct MosaicCell: Hashable, Sendable {
    public enum State: Hashable, Sendable {
        /// 占位（对齐星期）
        case blank
        case value(Double)
        case resting
        case future
    }
    public var state: State
    public var repaired: Bool
    public var hasJournal: Bool
    public var badgeText: String?

    public init(_ state: State, repaired: Bool = false, hasJournal: Bool = false, badgeText: String? = nil) {
        self.state = state
        self.repaired = repaired
        self.hasJournal = hasJournal
        self.badgeText = badgeText
    }
}

/// 单个习惯的贡献马赛克（列 = 周，行 = 星期一…日）。Canvas 绘制，年视图也不卡。
public struct HabitMosaic: View {
    private let cells: [MosaicCell]
    private let mineral: Mineral
    private let tile: CGFloat
    private let gap: CGFloat
    private let showValues: Bool
    private let animateEntrance: Bool

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    public init(
        cells: [MosaicCell],
        mineral: Mineral,
        tile: CGFloat = 12,
        gap: CGFloat = 3,
        showValues: Bool = false,
        animateEntrance: Bool = false
    ) {
        self.cells = cells
        self.mineral = mineral
        self.tile = tile
        self.gap = gap
        self.showValues = showValues
        self.animateEntrance = animateEntrance
    }

    private var columns: Int { max(1, Int((Double(cells.count) / 7).rounded(.up))) }

    public var body: some View {
        let cells = cells, tile = tile, gap = gap, showValues = showValues
        let color = mineral.pigment
        let deep = mineral.deep
        let empty = theme.heatEmpty
        let hatch = theme.textTertiary.opacity(0.4)
        let future = theme.hairline
        let journalDot = theme.textSecondary
        let textPrimary = theme.textPrimary
        Canvas { ctx, _ in
            let cornerRadius = min(Radius.tile, max(1.0, tile * 0.28))
            for (i, cell) in cells.enumerated() {
                let rect = CGRect(x: CGFloat(i / 7) * (tile + gap), y: CGFloat(i % 7) * (tile + gap),
                                  width: tile, height: tile)
                let path = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
                switch cell.state {
                case .blank:
                    continue
                case .future:
                    ctx.stroke(path, with: .color(future), lineWidth: 0.75)
                case .value(let v):
                    ctx.fill(path, with: .color(empty))
                    if v > 0 { ctx.fill(path, with: .color(color.opacity(Heat.opacity(for: v)))) }
                    if showValues, let label = cell.badgeText, !label.isEmpty, tile >= 12 {
                        let resolved = ctx.resolve(
                            Text(label)
                                .font(.system(size: max(6, tile * 0.44), weight: .semibold, design: .rounded))
                                .foregroundStyle(v >= 0.67 ? deep : textPrimary.opacity(0.6))
                        )
                        ctx.draw(resolved, at: CGPoint(x: rect.midX, y: rect.midY))
                    }
                case .resting:
                    ctx.fill(path, with: .color(empty))
                    var lines = Path()
                    var x = rect.minX - rect.height
                    while x < rect.maxX {
                        lines.move(to: CGPoint(x: x, y: rect.maxY))
                        lines.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                        x += 3
                    }
                    var clipped = ctx
                    clipped.clip(to: path)
                    clipped.stroke(lines, with: .color(hatch), lineWidth: 0.75)
                }
                if cell.repaired {
                    let inner = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .path(in: rect.insetBy(dx: 0.5, dy: 0.5))
                    ctx.stroke(inner, with: .color(.dsGold), lineWidth: tile < 7 ? 0.8 : 1)
                }
                if cell.hasJournal && tile >= 10 {
                    let dotRect = CGRect(x: rect.maxX - 3.5, y: rect.minY + 1.5, width: 2.2, height: 2.2)
                    ctx.fill(Path(ellipseIn: dotRect), with: .color(journalDot))
                }
            }
        }
        .frame(width: CGFloat(columns) * (tile + gap) - gap, height: 7 * (tile + gap) - gap)
        .opacity(!animateEntrance || revealed || reduceMotion ? 1 : 0)
        .scaleEffect(!animateEntrance || revealed || reduceMotion ? 1 : 0.985, anchor: .trailing)
        .onAppear {
            guard animateEntrance && !reduceMotion else { revealed = true; return }
            withAnimation(.easeOut(duration: 0.52)) { revealed = true }
        }
        .accessibilityHidden(true)
    }
}
