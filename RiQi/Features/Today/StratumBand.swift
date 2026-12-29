import SwiftUI
import RiQiCore
import RiQiDesign

/// 地层底部的单日微砖状态（本周七日速览）。
struct StratumDayDot: Identifiable, Hashable {
    var id: Int { dayOffset }
    let dayOffset: Int
    let label: String
    let fraction: Double
    let isResting: Bool
    let isDue: Bool
    let isSelected: Bool
    let isFuture: Bool
}

/// 地层上需要展示的内容（由数据层计算）。
struct BandDisplay {
    enum Trailing {
        case check(done: Bool)
        case quantity(value: String, unit: String)
        case checklist(done: Int, total: Int)
        case abstain(days: Int)
        case resting
    }
    var subtitle: String
    var trailing: Trailing
    var isScheduledOff: Bool = false
    var weekDots: [StratumDayDot] = []
    var footerRight: String = ""
}

extension HabitStore {
    func display(for h: HabitSnapshot, day: Int? = nil) -> BandDisplay {
        let d = day ?? selectedDay
        let weekOffsets = self.weekOffsets()
        let dots: [StratumDayDot] = weekOffsets.map { offset in
            let dt = Fmt.date(offset: offset, from: referenceDate)
            let isFuture = offset > 0
            let f = isFuture ? 0 : fraction(h, day: offset)
            let rest = !isFuture && isResting(h, day: offset)
            let due = h.kind.isAbstain ? true : isDue(h, day: offset)
            return StratumDayDot(
                dayOffset: offset,
                label: Fmt.weekdayShort(dt),
                fraction: f,
                isResting: rest,
                isDue: due,
                isSelected: offset == d,
                isFuture: isFuture
            )
        }

        let footerRight: String
        if h.kind.isAbstain {
            footerRight = "累计 \(totalCompletedDays(of: h)) 天"
        } else {
            let monthDays = monthlyRates(of: h, months: 1).last?.completedDays ?? 0
            let total = totalCompletedDays(of: h)
            footerRight = monthDays > 0 ? "本月 \(monthDays) 天 · 累计 \(total) 天" : "累计 \(total) 天"
        }

        if isResting(h, day: d) {
            return BandDisplay(
                subtitle: "休息中 · 不影响连续",
                trailing: .resting,
                weekDots: dots,
                footerRight: footerRight
            )
        }

        let v = raw(h, day: d)
        let due = isDue(h, day: d)
        let quotaSuffix: String
        if let wp = weeklyProgress(h, day: d) {
            quotaSuffix = " · 本周 \(wp.done)/\(wp.target)"
        } else if let mp = monthlyProgress(h, day: d) {
            quotaSuffix = " · 本月 \(mp.done)/\(mp.target)"
        } else {
            quotaSuffix = ""
        }

        switch h.kind {
        case .check:
            let sub: String
            if !due && v <= 0 {
                sub = "\(h.cadence) · 今日非计划日"
            } else {
                sub = "\(h.cadence)\(quotaSuffix) · 连续 \(h.streak) 天"
            }
            return BandDisplay(
                subtitle: sub,
                trailing: .check(done: v > 0),
                isScheduledOff: !due && v <= 0,
                weekDots: dots,
                footerRight: footerRight
            )

        case .quantity(let target, _, let unit):
            let sub: String
            if !due && v <= 0 {
                sub = "目标 \(Fmt.number(target)) \(unit) · 今日非计划日"
            } else {
                sub = "目标 \(Fmt.number(target)) \(unit)\(quotaSuffix) · 连续 \(h.streak) 天"
            }
            return BandDisplay(
                subtitle: sub,
                trailing: .quantity(value: Fmt.number(v), unit: unit),
                isScheduledOff: !due && v <= 0,
                weekDots: dots,
                footerRight: footerRight
            )

        case .checklist(let steps):
            let mask = completedStepsMask(h, day: d)
            let done = min(steps.count, Int(v))
            let nextStep = (0..<steps.count).first(where: { (mask & (1 << $0)) == 0 }).map { steps[$0] }
            let sub = done < steps.count
                ? "下一步：\(nextStep ?? steps[done])"
                : "全部完成 · 连续 \(h.streak) 天"
            return BandDisplay(
                subtitle: sub,
                trailing: .checklist(done: done, total: steps.count),
                isScheduledOff: !due && v <= 0,
                weekDots: dots,
                footerRight: footerRight
            )

        case .abstain(_, let best):
            let days = abstainDays(h, day: d)
            let recordBest = max(best, h.bestStreak)
            let sub = recordBest > 0
                ? "上一段 \(recordBest) 天 · 下个里程碑 \(Self.milestone(after: days)) 天"
                : "下个里程碑 \(Self.milestone(after: days)) 天"
            return BandDisplay(
                subtitle: sub,
                trailing: .abstain(days: days),
                weekDots: dots,
                footerRight: footerRight
            )
        }
    }
}

/// 地层 Stratum —— 今日页的舒展陶砖剖面（136pt，内嵌本周七日微砖带与月度累计）。
///
/// 清晰直接的点击分区（无长按）：
/// - 点击右侧圆圈 / 数值 / 步骤砖热区：立即打卡 / 累加 / 推进步骤（注墨从圆圈处径向晕开）
/// - 点击地层其余任意位置：直接进入习惯档案详情
/// - 量化地层依然支持横向拖拽直接调节数值
struct StratumBand: View {
    let habit: HabitSnapshot
    let fraction: Double
    let display: BandDisplay
    var rawValue: Double = 0
    var isResting: Bool = false
    var isRepaired: Bool = false
    var onCheckIn: () -> Void
    var onOpen: () -> Void
    var onDragQuantity: ((Double) -> Void)? = nil

    @State private var origin: UnitPoint = .init(x: 0.90, y: 0.36)
    @State private var size: CGSize = .zero
    @State private var dragActive = false
    @State private var dragRejected = false
    @State private var dragStartValue: Double = 0
    @State private var dragPreviewValue: Double? = nil
    @State private var lastSnappedValue: Double? = nil

    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var mode: InkMaskShape.Mode {
        if case .check = habit.kind { return .radial }
        return .leading
    }

    private var activeFraction: Double {
        if let preview = dragPreviewValue, case .quantity(let target, _, _) = habit.kind, target > 0 {
            return max(0, min(1, preview / target))
        }
        return fraction
    }

    private var activeDisplay: BandDisplay {
        if let preview = dragPreviewValue, case .quantity(_, _, let unit) = habit.kind {
            var copy = display
            copy.trailing = .quantity(value: Fmt.number(preview), unit: unit)
            return copy
        }
        return display
    }

    private var canCheckInTrailing: Bool {
        !isResting && !habit.kind.isAbstain
    }

    var body: some View {
        Submerged(mode, amount: activeFraction, origin: origin) {
            content(submerged: false)
                .background(theme.canvas)
        } ink: {
            content(submerged: true)
                .background {
                    if habit.kind.isAbstain {
                        ZStack { theme.canvas; habit.mineral.color.opacity(0.65) }
                    } else {
                        habit.mineral.color
                    }
                }
        }
        .overlay {
            if isResting {
                Hatch(color: theme.textTertiary.opacity(0.18), spacing: 6)
            }
        }
        .overlay(alignment: .leading) {
            if isRepaired && activeFraction > 0 {
                Rectangle()
                    .fill(Color.dsGold)
                    .frame(width: 2)
            }
        }
        .overlay(alignment: .bottom) { Hairline() }
        .frame(minHeight: Stratum.height)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // 左右明确点击热区：主体进详情，右侧专属热区打卡
        .overlay {
            HStack(spacing: 0) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !dragActive else { return }
                        Haptics.shared.play(.tick)
                        onOpen()
                    }

                if canCheckInTrailing {
                    Color.clear
                        .frame(width: trailingTapWidth)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            guard !dragActive else { return }
                            if size.width > 0 {
                                let cx = max(0.5, (size.width - Space.l - 17) / size.width)
                                origin = UnitPoint(x: cx, y: 0.36)
                            }
                            onCheckIn()
                        }
                }
            }
        }
        .simultaneousGesture(quantityDragGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(habit.name))
        .accessibilityValue(Text(accessibilityValue))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "打开档案", onOpen)
        .accessibilityAction(named: "记录今天", onCheckIn)
    }

    private var trailingTapWidth: CGFloat {
        switch activeDisplay.trailing {
        case .check: return 86
        case .quantity: return 118
        case .checklist: return 98
        case .abstain, .resting: return 0
        }
    }

    /// 量化地层横向拖拽手势：方向锁定（仅横向主导时激活），绝不干扰纵向滚动。
    private var quantityDragGesture: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .local)
            .onChanged { value in
                guard case .quantity(let target, let step, _) = habit.kind,
                      !isResting,
                      onDragQuantity != nil,
                      size.width > 40 else { return }

                let dx = value.translation.width
                let dy = value.translation.height
                if !dragActive {
                    if dragRejected { return }
                    if abs(dy) > 10 && abs(dy) >= abs(dx) {
                        dragRejected = true
                        return
                    }
                    guard abs(dx) > abs(dy) * 1.35, abs(dx) > 14 else { return }
                    dragActive = true
                    dragStartValue = rawValue
                    lastSnappedValue = rawValue
                }

                let deltaFraction = Double(dx / size.width)
                let rawCandidate = max(0, min(target * 1.5, dragStartValue + deltaFraction * target))
                let snapped = (rawCandidate / step).rounded() * step
                dragPreviewValue = snapped

                if lastSnappedValue != snapped {
                    lastSnappedValue = snapped
                    let p = target > 0 ? min(1, snapped / target) : 0
                    Haptics.shared.play(.progress(p))
                }
            }
            .onEnded { _ in
                let finalValue = dragActive ? dragPreviewValue : nil
                dragActive = false
                dragRejected = false
                dragPreviewValue = nil
                lastSnappedValue = nil
                if let finalValue {
                    onDragQuantity?(finalValue)
                }
            }
    }

    @ViewBuilder
    private func content(submerged: Bool) -> some View {
        let deepInk = submerged && !habit.kind.isAbstain
        let primary = deepInk ? habit.mineral.deep : theme.textPrimary
        let secondary = deepInk ? habit.mineral.deep.opacity(0.72) : theme.textSecondary
        let contentOpacity: Double = isResting ? 0.62 : (activeDisplay.isScheduledOff ? 0.68 : 1)

        VStack(alignment: .leading, spacing: Space.m) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s) {
                    HStack(alignment: .center, spacing: Space.m) {
                        symbolIcon(deepInk: deepInk, primary: primary)
                        titleBlock(primary: primary, secondary: secondary)
                    }
                    trailing(primary: primary, secondary: secondary, submerged: submerged)
                        .padding(.leading, Stratum.symbolWidth + Space.m)
                }
            } else {
                HStack(alignment: .center, spacing: Space.m) {
                    symbolIcon(deepInk: deepInk, primary: primary)
                    titleBlock(primary: primary, secondary: secondary)
                    Spacer(minLength: Space.s)
                    trailing(primary: primary, secondary: secondary, submerged: submerged)
                }
            }

            if !activeDisplay.weekDots.isEmpty {
                weekRibbon(
                    dots: activeDisplay.weekDots,
                    footerRight: activeDisplay.footerRight,
                    primary: primary,
                    secondary: secondary,
                    deepInk: deepInk
                )
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, minHeight: Stratum.height, alignment: .center)
        .opacity(contentOpacity)
        .overlay { stepTicks(color: primary) }
    }

    /// 内嵌本周七日微砖带 + 右侧累计信息：充实单日地层纵深，一瞥尽览本周节律。
    private func weekRibbon(
        dots: [StratumDayDot],
        footerRight: String,
        primary: Color,
        secondary: Color,
        deepInk: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: Space.s) {
            HStack(spacing: 8) {
                ForEach(dots) { dot in
                    VStack(spacing: 4) {
                        miniBrick(dot: dot, primary: primary, deepInk: deepInk)
                        Text(dot.label)
                            .font(.dsSerif(size: 10, weight: dot.isSelected ? .bold : .medium))
                            .foregroundStyle(dot.isSelected ? primary : secondary.opacity(0.78))
                            .fixedSize()
                    }
                }
            }
            .fixedSize()
            .layoutPriority(1)

            Spacer(minLength: Space.xs)

            if !footerRight.isEmpty {
                Text(footerRight)
                    .font(.dsMicro)
                    .foregroundStyle(secondary.opacity(0.88))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.leading, Stratum.symbolWidth + Space.m)
    }

    private func miniBrick(dot: StratumDayDot, primary: Color, deepInk: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        let activeFill = deepInk ? primary.opacity(0.72) : habit.mineral.pigment
        let emptyFill = deepInk ? primary.opacity(0.14) : theme.heatEmpty
        let futureStroke = deepInk ? primary.opacity(0.32) : theme.textTertiary.opacity(0.48)

        return ZStack {
            if dot.isFuture {
                shape.strokeBorder(futureStroke, style: StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
            } else if dot.fraction > 0 {
                shape.fill(activeFill.opacity(Heat.opacity(for: dot.fraction)))
            } else if dot.isResting {
                shape.fill(emptyFill)
                Hatch(color: (deepInk ? primary : theme.textTertiary).opacity(0.50), spacing: 3, lineWidth: 0.75)
                    .clipShape(shape)
                shape.strokeBorder((deepInk ? primary : theme.textTertiary).opacity(0.24), lineWidth: 0.5)
            } else if !dot.isDue {
                Circle()
                    .fill((deepInk ? primary : theme.textTertiary).opacity(0.36))
                    .frame(width: 4, height: 4)
            } else {
                shape.fill(emptyFill)
            }
        }
        .frame(width: 14, height: 14)
        .overlay {
            if dot.isSelected {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .strokeBorder(primary.opacity(0.68), lineWidth: 1)
                    .padding(-1.5)
            }
        }
    }

    private func symbolIcon(deepInk: Bool, primary: Color) -> some View {
        Image(systemName: habit.symbol)
            .font(.system(size: 19, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(deepInk ? primary : habit.mineral.pigment)
            .frame(width: Stratum.symbolWidth, alignment: .center)
    }

    private func titleBlock(primary: Color, secondary: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(habit.name)
                .font(.dsBand)
                .tracking(-0.2)
                .foregroundStyle(primary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            Text(activeDisplay.subtitle)
                .font(.dsCaption)
                .foregroundStyle(secondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
        }
    }

    @ViewBuilder
    private func trailing(primary: Color, secondary: Color, submerged: Bool) -> some View {
        switch activeDisplay.trailing {
        case .check:
            ZStack {
                Circle()
                    .strokeBorder(primary.opacity(submerged ? 0.45 : 0.28), lineWidth: 1.75)
                if submerged {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(primary)
                }
            }
            .frame(width: 34, height: 34)

        case .quantity(let value, let unit):
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.dsNumericL)
                    .foregroundStyle(primary)
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.dsCaption)
                    .foregroundStyle(secondary)
            }

        case .checklist(let done, let total):
            if total <= 6 {
                HStack(spacing: 5) {
                    ForEach(0..<total, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(primary.opacity(i < done ? 0.88 : 0.16))
                            .frame(width: 6, height: 18)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(done)")
                        .font(.dsNumeric)
                        .foregroundStyle(primary)
                        .contentTransition(.numericText())
                    Text("/\(total)")
                        .font(.dsCaption)
                        .foregroundStyle(secondary)
                }
            }

        case .abstain(let days):
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(days)")
                    .font(.dsNumericL)
                    .foregroundStyle(primary)
                Text("天")
                    .font(.dsCaption)
                    .foregroundStyle(secondary)
            }

        case .resting:
            Image(systemName: "moon.zzz")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(secondary)
                .frame(width: 34, height: 34)
        }
    }

    @ViewBuilder
    private func stepTicks(color: Color) -> some View {
        if case .checklist(let steps) = habit.kind, steps.count > 1, steps.count <= 10 {
            GeometryReader { geo in
                ForEach(1..<steps.count, id: \.self) { i in
                    Rectangle()
                        .fill(color.opacity(0.08))
                        .frame(width: 0.5)
                        .offset(x: geo.size.width * CGFloat(i) / CGFloat(steps.count))
                }
            }
            .allowsHitTesting(false)
        }
    }

    private var accessibilityValue: String {
        switch activeDisplay.trailing {
        case .check(let done): done ? "已完成" : "未完成"
        case .quantity(let value, let unit): "\(value) \(unit)"
        case .checklist(let done, let total): "\(done) / \(total) 步"
        case .abstain(let days): "已坚持 \(days) 天"
        case .resting: "休息中"
        }
    }
}
