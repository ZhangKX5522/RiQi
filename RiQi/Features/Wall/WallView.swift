import SwiftUI
import RiQiCore
import RiQiDesign

/// 墙 · 一年（120fps 单 Canvas 按月渲染 + O(1) 预计算缓存）
///
/// 从「今日」拉远，一天被压缩成一块砖。完成的层沉在砖底，
/// 一年的砖按月砌成一面墙——这就是你的作品。
struct WallView: View {
    @Bindable var store: HabitStore
    var onPickDay: (Int) -> Void
    var onShareWall: (Int?, HabitSnapshot?) -> Void = { _, _ in }

    @State private var selectedYear: Int? = nil
    @State private var filterHabitID: UUID? = nil
    @Environment(\.theme) private var theme
    @Environment(\.isSnapshotting) private var snapshotting

    private var years: [Int] { store.availableYears() }
    private var displayYear: Int {
        selectedYear ?? Fmt.calendar.component(.year, from: store.referenceDate)
    }
    private var filteredHabit: HabitSnapshot? {
        filterHabitID.flatMap { store.habit(id: $0) }
    }

    var body: some View {
        let wall = store.wallData(forYear: selectedYear, filterHabitID: filterHabitID)

        ZStack(alignment: .top) {
            Scroller(anchor: .bottom) {
                wallStack(wall: wall)
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.xl)
                    .padding(.bottom, 160)
            }

            if !snapshotting {
                LinearGradient(
                    colors: [theme.canvas, theme.canvas.opacity(0.92), theme.canvas.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 64)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
            }

            // 悬浮于右上角的极简玻璃圆钮（与今日页设置按钮同位对齐）
            HStack {
                Spacer()
                Menu {
                    Button {
                        Haptics.shared.play(.tick)
                        onShareWall(displayYear, filteredHabit)
                    } label: {
                        Label("生成年度画卷海报", systemImage: "square.and.arrow.up")
                    }

                    if years.count > 1 {
                        Section("年份") {
                            Button("近一年") {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.settle) { selectedYear = nil }
                            }
                            ForEach(years, id: \.self) { y in
                                Button("\(y) 年") {
                                    Haptics.shared.play(.tick)
                                    withAnimation(Motion.settle) { selectedYear = y }
                                }
                            }
                        }
                    }

                    if !store.habits.isEmpty {
                        Section("筛选习惯") {
                            Button("全部习惯") {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.settle) { filterHabitID = nil }
                            }
                            ForEach(store.habits.filter { !$0.kind.isAbstain }) { h in
                                Button(h.name) {
                                    Haptics.shared.play(.tick)
                                    withAnimation(Motion.settle) { filterHabitID = h.id }
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: filterHabitID == nil ? "ellipsis" : "line.3.horizontal.decrease")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .accessibilityLabel("墙面选项与分享")
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.m + Space.xs)
        }
    }

    @ViewBuilder
    private func wallStack(wall: HabitStore.PrecomputedWall) -> some View {
        // 每月仅 1 个轻量 Canvas，共约 13 个视图，VStack 与 LazyVStack 均瞬时完成且无布局跳动
        VStack(alignment: .leading, spacing: Space.xl) {
            header(built: wall.builtCount, perfect: wall.perfectCount)

            if !store.habits.isEmpty {
                filterStrip
            }

            if wall.builtCount == 0 && store.habits.isEmpty {
                emptyWall
            } else {
                ForEach(wall.months) { month in
                    HStack(alignment: .top, spacing: Space.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(month.title)
                                .font(.dsCaption.weight(.semibold))
                                .foregroundStyle(theme.textSecondary)
                            if month.id == wall.months.first?.id || month.month == 1 {
                                Text(String(month.year))
                                    .font(.dsMicro)
                                    .foregroundStyle(theme.textTertiary)
                            }
                        }
                        .frame(width: 44, alignment: .leading)
                        .padding(.top, 2)

                        WallMonthCanvas(
                            month: month,
                            bricksByDay: wall.bricksByDay,
                            onPickDay: { day in
                                Haptics.shared.play(.tick)
                                onPickDay(day)
                            }
                        )
                    }
                }
            }
        }
    }

    private func header(built: Int, perfect: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(String(displayYear))
                    .font(.dsSerif(size: 70, weight: .medium, optical: .display, monospacedDigits: true))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
                if years.count > 1 {
                    Menu {
                        Button("近一年") {
                            Haptics.shared.play(.tick)
                            withAnimation(Motion.settle) { selectedYear = nil }
                        }
                        ForEach(years, id: \.self) { y in
                            Button("\(y) 年") {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.settle) { selectedYear = y }
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.textTertiary)
                    }
                    .accessibilityLabel("切换年份")
                }
            }
            HStack(spacing: 6) {
                Text("已砌 \(built) 块")
                if filterHabitID == nil {
                    Text("·")
                    Circle().fill(Color.dsGold).frame(width: 5, height: 5)
                    Text("完整 \(perfect) 天")
                } else if let fh = filteredHabit {
                    Text("·")
                    Circle().fill(fh.mineral.pigment).frame(width: 5, height: 5)
                    Text(fh.name)
                        .foregroundStyle(theme.textPrimary)
                }
            }
            .font(.dsCaption)
            .foregroundStyle(theme.textSecondary)
            Text("每块砖是一天，每一层是一个习惯。")
                .font(.dsJournal.italic())
                .foregroundStyle(theme.textTertiary)
                .padding(.top, Space.xs)
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.xs) {
                filterChip(title: "全部", mineral: nil, active: filterHabitID == nil) {
                    Haptics.shared.play(.tick)
                    withAnimation(Motion.settle) { filterHabitID = nil }
                }
                ForEach(store.habits.filter { !$0.kind.isAbstain }) { h in
                    filterChip(title: h.name, mineral: h.mineral, active: filterHabitID == h.id) {
                        Haptics.shared.play(.tick)
                        withAnimation(Motion.settle) {
                            filterHabitID = filterHabitID == h.id ? nil : h.id
                        }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func filterChip(title: String, mineral: Mineral?, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let mineral {
                    Circle().fill(mineral.pigment).frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.dsCaption.weight(active ? .semibold : .medium))
            }
            .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .overlay {
                Capsule().strokeBorder(active ? theme.textPrimary : theme.hairline, lineWidth: active ? 1 : 0.5)
            }
        }
        .buttonStyle(.plain)
    }

    private var emptyWall: some View {
        VStack(spacing: Space.m) {
            Text("砖块会在这里，一块一块地出现。")
                .font(.dsJournal.italic())
                .foregroundStyle(theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.xxl)
    }
}

/// 单月高性能 GPU Canvas 渲染器：将原本每月 ~300 个 SwiftUI 嵌套视图压缩为 1 个 Canvas，
/// 完美还原沉积式分层、斜线休假纹、金缮补卡内描边、日记圆点、今日外框与完美日金点。
private struct WallMonthCanvas: View {
    let month: WallMonth
    let bricksByDay: [Int: HabitStore.PrecomputedBrick]
    var onPickDay: (Int) -> Void

    @State private var measuredWidth: CGFloat = 306
    @Environment(\.theme) private var theme

    private let hGap: CGFloat = 5
    private let vGap: CGFloat = 11
    private let cornerRadius: CGFloat = 4

    private var rows: Int {
        max(1, Int((Double(month.leadingBlanks + month.days.count) / 7.0).rounded(.up)))
    }

    private func metrics(for width: CGFloat) -> (brickW: CGFloat, brickH: CGFloat, totalH: CGFloat) {
        let w = max(120, width)
        let brickW = (w - hGap * 6) / 7.0
        let brickH = brickW / 0.8
        let totalH = CGFloat(rows) * brickH + CGFloat(max(0, rows - 1)) * vGap + 10
        return (brickW, brickH, totalH)
    }

    var body: some View {
        let m = metrics(for: measuredWidth)
        let heatEmpty = theme.heatEmpty
        let hatchColor = theme.textTertiary.opacity(0.35)
        let journalColor = theme.textSecondary
        let todayStroke = theme.textTertiary

        Canvas { ctx, size in
            let cm = metrics(for: size.width)
            let insetX: CGFloat = 0

            for (idx, day) in month.days.enumerated() {
                let slot = month.leadingBlanks + idx
                let col = slot % 7
                let row = slot / 7
                let x = insetX + CGFloat(col) * (cm.brickW + hGap)
                let y = CGFloat(row) * (cm.brickH + vGap)
                let rect = CGRect(x: x, y: y, width: cm.brickW, height: cm.brickH)
                let shapePath = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)

                let data = bricksByDay[day]
                ctx.fill(shapePath, with: .color(heatEmpty))

                if let data {
                    if data.isResting {
                        var hatch = Path()
                        var hx = rect.minX - rect.height
                        while hx < rect.maxX {
                            hatch.move(to: CGPoint(x: hx, y: rect.maxY))
                            hatch.addLine(to: CGPoint(x: hx + rect.height, y: rect.minY))
                            hx += 3.5
                        }
                        var clipped = ctx
                        clipped.clip(to: shapePath)
                        clipped.stroke(hatch, with: .color(hatchColor), lineWidth: 1)
                    } else if !data.layers.isEmpty {
                        // 空层在上，完成的层像沉积物从底部向上堆积
                        let sorted = data.layers.enumerated()
                            .sorted { a, b in
                                a.element.amount == b.element.amount ? a.offset < b.offset : a.element.amount < b.element.amount
                            }
                            .map(\.element)
                        let layerH = rect.height / CGFloat(sorted.count)
                        var clipped = ctx
                        clipped.clip(to: shapePath)
                        for (li, layer) in sorted.enumerated() where layer.amount > 0 {
                            let ly = rect.minY + CGFloat(li) * layerH
                            let lRect = CGRect(x: rect.minX, y: ly, width: rect.width, height: layerH + 0.35)
                            clipped.fill(
                                Path(lRect),
                                with: .color(layer.mineral.pigment.opacity(Heat.opacity(for: layer.amount)))
                            )
                        }
                    }

                    if data.isRepaired {
                        let inner = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .path(in: rect.insetBy(dx: 0.5, dy: 0.5))
                        ctx.stroke(inner, with: .color(.dsGold), lineWidth: 1)
                    }

                    if data.hasJournal {
                        let dot = CGRect(x: rect.maxX - 6, y: rect.minY + 3, width: 3, height: 3)
                        ctx.fill(Path(ellipseIn: dot), with: .color(journalColor))
                    }

                    if data.isToday {
                        let outerRect = rect.insetBy(dx: -2.2, dy: -2.2)
                        let outer = RoundedRectangle(cornerRadius: cornerRadius + 2.2, style: .continuous)
                            .path(in: outerRect)
                        ctx.stroke(outer, with: .color(todayStroke), lineWidth: 1.25)
                    }

                    if data.isPerfect {
                        let goldDot = CGRect(x: rect.midX - 2, y: rect.maxY + 3.5, width: 4, height: 4)
                        ctx.fill(Path(ellipseIn: goldDot), with: .color(.dsGold))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: m.totalH)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { w in
            if abs(w - measuredWidth) > 0.5 { measuredWidth = w }
        }
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { loc in
            let cm = metrics(for: measuredWidth)
            let stepX = cm.brickW + hGap
            let stepY = cm.brickH + vGap
            let col = Int(loc.x / stepX)
            let row = Int(loc.y / stepY)
            guard (0..<7).contains(col), row >= 0, row < rows else { return }
            let dayIdx = row * 7 + col - month.leadingBlanks
            guard dayIdx >= 0, dayIdx < month.days.count else { return }
            onPickDay(month.days[dayIdx])
        }
    }
}
