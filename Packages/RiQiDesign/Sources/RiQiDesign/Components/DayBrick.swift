import SwiftUI

/// 一块砖里的一层：某个习惯在这一天的完成度。
nonisolated public struct BrickLayer: Hashable, Sendable {
    public var mineral: Mineral
    public var amount: Double
    public init(mineral: Mineral, amount: Double) {
        self.mineral = mineral
        self.amount = amount
    }
}

/// 「日砖」—— 一天被压缩成的一块砖。
///
/// 当天的每个习惯是一层；完成的层像沉积物一样**从底部往上堆积**，
/// 未完成的层留在上方保持空白。于是砖块的"饱满程度"一眼可读，
/// 而层的颜色告诉你那天完成了什么。周历条、墙、小组件、App 图标都用它。
public struct DayBrick: View {
    public var layers: [BrickLayer]
    public var isToday: Bool
    public var isSelected: Bool
    public var isPerfect: Bool
    public var isRepaired: Bool
    public var isResting: Bool
    public var isFuture: Bool
    public var hasJournal: Bool
    public var cornerRadius: CGFloat
    public var perfectDotOffset: CGFloat

    @Environment(\.theme) private var theme

    public init(layers: [BrickLayer], isToday: Bool = false, isSelected: Bool = false,
                isPerfect: Bool = false, isRepaired: Bool = false, isResting: Bool = false,
                isFuture: Bool = false, hasJournal: Bool = false,
                cornerRadius: CGFloat = Radius.tileL, perfectDotOffset: CGFloat = 9) {
        self.layers = layers
        self.isToday = isToday
        self.isSelected = isSelected
        self.isPerfect = isPerfect
        self.isRepaired = isRepaired
        self.isResting = isResting
        self.isFuture = isFuture
        self.hasJournal = hasJournal
        self.cornerRadius = cornerRadius
        self.perfectDotOffset = perfectDotOffset
    }

    /// 空层在上，饱满的层沉在下面。
    private var sediment: [BrickLayer] {
        layers.enumerated()
            .sorted { a, b in
                a.element.amount == b.element.amount ? a.offset < b.offset : a.element.amount < b.element.amount
            }
            .map(\.element)
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            if isFuture {
                shape.strokeBorder(theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            } else {
                shape.fill(theme.heatEmpty)
                if isResting {
                    Hatch(color: theme.textTertiary.opacity(0.35), spacing: 3).clipShape(shape)
                } else if !layers.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(sediment.enumerated()), id: \.offset) { _, layer in
                            Rectangle().fill(
                                layer.amount > 0 ? layer.mineral.pigment.opacity(Heat.opacity(for: layer.amount)) : .clear
                            )
                        }
                    }
                    .clipShape(shape)
                }
                if isRepaired {
                    shape.strokeBorder(Color.dsGold, lineWidth: 1)
                }
            }
        }
        .overlay {
            if isToday || isSelected {
                RoundedRectangle(cornerRadius: cornerRadius + 2.5, style: .continuous)
                    .strokeBorder(isSelected ? theme.textPrimary : theme.textTertiary, lineWidth: 1.25)
                    .padding(-2.5)
            }
        }
        .overlay(alignment: .topTrailing) {
            if hasJournal && !isFuture {
                Circle()
                    .fill(theme.textSecondary)
                    .frame(width: 3, height: 3)
                    .padding(3)
            }
        }
        .overlay(alignment: .bottom) {
            if isPerfect {
                Circle()
                    .fill(Color.dsGold)
                    .frame(width: 4, height: 4)
                    .offset(y: perfectDotOffset)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: Text {
        if isFuture { return Text("未来") }
        if isResting { return Text("休息日") }
        let done = layers.filter { $0.amount >= 1 }.count
        return Text("完成 \(done) / \(layers.count)\(isPerfect ? "，完整的一天" : "")")
    }
}
