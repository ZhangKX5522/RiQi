import SwiftUI
import Charts
import RiQiCore
import RiQiDesign

/// 习惯档案 Folio
///
/// 从地层"放大"进入：那条地层撑满屏幕上半部，成为档案的封面。
/// 下方是纯排版的信息——没有卡片，只有字、发丝线、年/月交互马赛克、三款图表和金线。
struct HabitFolioView: View {
    let habit: HabitSnapshot
    @Bindable var store: HabitStore
    var onSharePoster: ((HabitSnapshot) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.isSnapshotting) private var snapshotting
    @AppStorage("riqi.heatmapShowValues") private var showHeatmapValues = false

    @State private var focusing = false
    @State private var editing = false
    @State private var journalDay: Int? = nil
    @State private var showingRelapseSheet = false
    @State private var showingDeleteConfirm = false
    @State private var heatmapMode: HeatmapMode = .year
    @State private var monthAnchorOffset = 0 // 0 = 本月, -1 = 上月...
    @State private var inspectedDayOffset: Int? = nil
    @State private var selectedStrengthID: Int? = nil
    @State private var selectedMonthID: String? = nil

    enum HeatmapMode: String, CaseIterable {
        case year = "年"
        case month = "月"
    }

    /// 实时绑定仓库中的最新快照。
    private var liveHabit: HabitSnapshot {
        store.habit(id: habit.id) ?? habit
    }

    var body: some View {
        let h = liveHabit
        ZStack(alignment: .topTrailing) {
            theme.canvas.ignoresSafeArea()

            Scroller {
                VStack(alignment: .leading, spacing: 0) {
                    cover(h)
                    facts(h)

                    if case .checklist(let steps) = h.kind {
                        section("今日步骤") {
                            checklistPanel(h, steps: steps)
                        }
                    }

                    section("热力") {
                        heatmapSection(h)
                    } trailing: {
                        heatmapModeSwitch
                    }

                    section("习惯强度") {
                        strengthChart(h).padding(.horizontal, Space.l)
                    }

                    section("月度完成率") {
                        monthlyBarChart(h).padding(.horizontal, Space.l)
                    }

                    let timeInsight = store.timeOfDay(of: h)
                    if !timeInsight.points.isEmpty {
                        section("时段规律") {
                            timeOfDayChart(h, points: timeInsight.points, summary: timeInsight.summary)
                                .padding(.horizontal, Space.l)
                        }
                    }

                    section("缝") { seams(h) }

                    actions(h)
                    managementFooter(h)
                }
            }
            .ignoresSafeArea(edges: .top)

            // 置于未忽略安全区的 ZStack 顶层，在真机灵动岛下方从容对齐，绝不与状态栏重叠
            HStack(spacing: Space.xs) {
                if let onSharePoster {
                    GlassIconButton(symbol: "square.and.arrow.up", tint: h.mineral.deep, label: "分享海报") {
                        Haptics.shared.play(.tick)
                        onSharePoster(h)
                    }
                }
                GlassIconButton(symbol: "slider.horizontal.3", tint: h.mineral.deep, label: "编辑习惯") {
                    Haptics.shared.play(.tick)
                    editing = true
                }
                GlassIconButton(symbol: "xmark", tint: h.mineral.deep, label: "关闭") {
                    dismiss()
                }
            }
            .padding(.trailing, Space.l)
            .padding(.top, Space.xs)
        }
        .fullScreenCover(isPresented: $focusing) {
            FocusView(store: store, habit: h).dsThemeRoot()
        }
        .sheet(isPresented: $editing) {
            ComposeSheet(store: store, editing: h).dsThemeRoot()
        }
        .sheet(isPresented: Binding(
            get: { journalDay != nil },
            set: { if !$0 { journalDay = nil } }
        )) {
            if let day = journalDay {
                JournalSheet(store: store, day: day).dsThemeRoot()
            }
        }
        .sheet(isPresented: $showingRelapseSheet) {
            AbstainRelapseSheet(habit: h, currentDays: store.abstainDays(h)) { reflection in
                Haptics.shared.play(.thud)
                withAnimation(Motion.settle) {
                    store.recordAbstainRelapse(h, reflection: reflection)
                }
            }
            .dsThemeRoot()
        }
        .confirmationDialog("删除「\(h.name)」", isPresented: $showingDeleteConfirm, titleVisibility: .visible) {
            Button("永久删除全部记录", role: .destructive) {
                Haptics.shared.play(.thud)
                NotificationManager.shared.removeReminder(forHabitID: h.id)
                store.delete(h)
                LocationAutomationManager.shared.syncRegions(for: store.habits)
                dismiss()
            }
            Button("改用归档保留历史") {
                Haptics.shared.play(.tap)
                store.setArchived(h, archived: true)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后将无法恢复此习惯的所有砖块与记录。如只想暂停，可以选择归档。")
        }
    }

    // MARK: - Cover

    private func cover(_ h: HabitSnapshot) -> some View {
        let deep = h.mineral.deep
        let heroNumber = h.kind.isAbstain ? store.abstainDays(h) : h.streak
        return ZStack(alignment: .bottomLeading) {
            h.mineral.color
            PaperGrain(opacity: 0.05)
            VStack(alignment: .leading, spacing: Space.xs) {
                Image(systemName: h.symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                Text(h.name)
                    .font(.dsDisplay)
                HStack(spacing: 6) {
                    if case .abstain(let since, _) = h.kind {
                        Text("戒除 · 始于 \(Fmt.dotted(since)) · 下个里程碑 \(HabitEngine.abstainMilestone(after: store.abstainDays(h))) 天")
                    } else {
                        Text("\(h.kind.title) · \(h.fullCadence)")
                    }
                    if h.isResting {
                        Text("· 休息中")
                    }
                    if h.healthMetric != .none {
                        Text("· 健康联动")
                    }
                }
                .font(.dsCaption)
                .opacity(0.75)

                Spacer()

                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    Text("\(heroNumber)")
                        .font(.dsHeroXL)
                        .tracking(-3)
                        .foregroundStyle(deep)
                        .contentTransition(.numericText())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("天").font(.dsSection)
                        Text(h.kind.isAbstain ? "已坚持" : "当前连续")
                            .font(.dsCaption)
                            .opacity(0.75)
                    }
                }
            }
            .foregroundStyle(deep)
            .padding(.horizontal, Space.l)
            .padding(.top, 108)
            .padding(.bottom, Space.l)
        }
        .frame(height: 400)
    }

    // MARK: - Facts Strip（三列居中对称，移除强度栏）

    private func facts(_ h: HabitSnapshot) -> some View {
        let rate = store.recent30Rate(of: h)
        let focusMins = store.totalFocusMinutes(of: h)
        let totalDays = store.totalCompletedDays(of: h)

        return HStack(spacing: 0) {
            fact("历史最佳", "\(h.bestStreak)", "天")
            Hairline(.vertical).frame(height: 44)
            fact("近 30 天", "\(rate)", "%")
            Hairline(.vertical).frame(height: 44)
            if focusMins > 0 {
                fact("专注", "\(focusMins)", "分")
            } else {
                fact("累计", "\(totalDays)", "天")
            }
        }
        .padding(.vertical, Space.l)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func fact(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .center, spacing: 6) {
            MicroLabel(title)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.dsNumericL)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, Space.s)
    }

    // MARK: - Checklist Steps (Interactive)

    private func checklistPanel(_ h: HabitSnapshot, steps: [String]) -> some View {
        let mask = store.completedStepsMask(h, day: 0)
        return VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { idx, title in
                let done = (mask & (1 << idx)) != 0
                Button {
                    let outcome = withAnimation(Motion.reward) {
                        store.toggleChecklistStep(h, stepIndex: idx, day: 0)
                    }
                    switch outcome {
                    case .perfectDay: Haptics.shared.play(.tiTiTum)
                    case .goalReached: Haptics.shared.play(.daDum)
                    case .undone: Haptics.shared.play(.thud)
                    case .progressed(let p): Haptics.shared.play(.progress(p))
                    default: Haptics.shared.play(.tick)
                    }
                } label: {
                    HStack(spacing: Space.m) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(done ? h.mineral.pigment : theme.heatEmpty)
                            .frame(width: 22, height: 22)
                            .overlay {
                                if done {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(theme.canvas)
                                }
                            }
                        Text(title)
                            .font(.dsBody)
                            .foregroundStyle(done ? theme.textPrimary : theme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.vertical, Space.s)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Hairline().padding(.leading, Space.l)
            }
        }
    }

    // MARK: - Heatmap (Year Mosaic + Interactive Month Grid)

    private var heatmapModeSwitch: some View {
        HStack(spacing: 4) {
            ForEach(HeatmapMode.allCases, id: \.self) { m in
                Button {
                    Haptics.shared.play(.tick)
                    withAnimation(Motion.settle) {
                        heatmapMode = m
                        inspectedDayOffset = nil
                    }
                } label: {
                    Text(m.rawValue)
                        .font(.dsMicro)
                        .foregroundStyle(heatmapMode == m ? theme.textPrimary : theme.textTertiary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .overlay {
                            if heatmapMode == m {
                                Capsule().strokeBorder(theme.textPrimary, lineWidth: 0.75)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func heatmapSection(_ h: HabitSnapshot) -> some View {
        switch heatmapMode {
        case .year:
            VStack(alignment: .leading, spacing: Space.xs) {
                if snapshotting {
                    Color.clear.frame(height: 7 * 15)
                        .overlay(alignment: .trailing) {
                            HabitMosaic(cells: store.history(of: h, days: 182),
                                        mineral: h.mineral,
                                        showValues: showHeatmapValues,
                                        animateEntrance: false)
                                .padding(.horizontal, Space.l)
                        }
                        .clipped()
                } else {
                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 6) {
                            yearMonthLabels
                            HabitMosaic(cells: store.history(of: h, days: 364),
                                        mineral: h.mineral,
                                        tile: 11,
                                        gap: 2.5,
                                        showValues: showHeatmapValues,
                                        animateEntrance: true)
                        }
                        .padding(.horizontal, Space.l)
                    }
                    .defaultScrollAnchor(.trailing)
                    .scrollIndicators(.hidden)
                }
            }

        case .month:
            monthCalendarHeatmap(h)
                .padding(.horizontal, Space.l)
        }
    }

    /// 年视图仅标注 1、4、7、10 月，避免拥挤（设计指南 §8.4）。
    private var yearMonthLabels: some View {
        let start = -363
        let startDate = Fmt.date(offset: start, from: store.referenceDate)
        let lead = Fmt.mondayIndex(startDate)
        let totalCells = lead + 364
        let cols = Int((Double(totalCells) / 7).rounded(.up))
        let colWidth: CGFloat = 11 + 2.5
        let quarterMonths: Set<Int> = [1, 4, 7, 10]

        var labels: [(col: Int, text: String)] = []
        var seen: Set<String> = []
        for d in start...0 {
            let dt = Fmt.date(offset: d, from: store.referenceDate)
            let m = Fmt.calendar.component(.month, from: dt)
            let y = Fmt.calendar.component(.year, from: dt)
            let tag = "\(y)-\(m)"
            if quarterMonths.contains(m) && !seen.contains(tag) {
                seen.insert(tag)
                let idx = lead + (d - start)
                labels.append((idx / 7, "\(m)月"))
            }
        }

        return ZStack(alignment: .leading) {
            Color.clear.frame(width: CGFloat(cols) * colWidth, height: 14)
            ForEach(labels, id: \.col) { item in
                Text(item.text)
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary)
                    .offset(x: CGFloat(item.col) * colWidth)
            }
        }
    }

    /// 月视图交互热力图（设计指南 §8.4）：40pt 圆角方砖，显示日期数字，点击放大 1.15 并浮出详情。
    private func monthCalendarHeatmap(_ h: HabitSnapshot) -> some View {
        let cal = Fmt.calendar
        let baseMonth = cal.date(byAdding: .month, value: monthAnchorOffset, to: store.referenceDate) ?? store.referenceDate
        let ym = DayCalendar.yearMonth(of: baseMonth, calendar: cal)
        let firstOfMonth = DayCalendar.date(fromDayKey: String(format: "%04d-%02d-01", ym.year, ym.month), calendar: cal) ?? baseMonth
        let daysInMonth = cal.range(of: .day, in: .month, for: firstOfMonth)?.count ?? 30
        let leading = DayCalendar.mondayIndex(firstOfMonth, calendar: cal)
        let cells: [Int?] = Array(repeating: nil, count: leading) + (0..<daysInMonth).map { dayIdx -> Int in
            let dt = cal.date(byAdding: .day, value: dayIdx, to: firstOfMonth) ?? firstOfMonth
            return DayCalendar.offset(of: dt, from: store.referenceDate, calendar: cal)
        }
        let weekdayHeaders = ["一", "二", "三", "四", "五", "六", "日"]

        return VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text("\(ym.year)年\(ym.month)月")
                    .font(.dsHabit)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                HStack(spacing: Space.m) {
                    Button {
                        Haptics.shared.play(.tick)
                        withAnimation(Motion.settle) {
                            monthAnchorOffset -= 1
                            inspectedDayOffset = nil
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        guard monthAnchorOffset < 0 else { return }
                        Haptics.shared.play(.tick)
                        withAnimation(Motion.settle) {
                            monthAnchorOffset += 1
                            inspectedDayOffset = nil
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(monthAnchorOffset < 0 ? theme.textSecondary : theme.textTertiary.opacity(0.4))
                    }
                    .buttonStyle(.plain)
                    .disabled(monthAnchorOffset >= 0)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(weekdayHeaders, id: \.self) { w in
                    Text(w)
                        .font(.dsMicro)
                        .foregroundStyle(theme.textTertiary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, dayOffset in
                    if let dayOffset {
                        monthTile(h, dayOffset: dayOffset)
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }

            if let inspected = inspectedDayOffset, inspected <= 0 {
                inspectedDayPopover(h, dayOffset: inspected)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }

    private func monthTile(_ h: HabitSnapshot, dayOffset: Int) -> some View {
        let dt = Fmt.date(offset: dayOffset, from: store.referenceDate)
        let dayNum = Fmt.calendar.component(.day, from: dt)
        let isFuture = dayOffset > 0
        let isToday = dayOffset == 0
        let resting = !isFuture && store.isResting(h, day: dayOffset)
        let frac = isFuture ? 0 : store.fraction(h, day: dayOffset)
        let repaired = !isFuture && store.isRepaired(h, day: dayOffset)
        let hasNote = !isFuture && store.hasJournal(day: dayOffset)
        let selected = inspectedDayOffset == dayOffset
        let shape = RoundedRectangle(cornerRadius: Radius.s, style: .continuous)

        return ZStack {
            if isFuture {
                shape.strokeBorder(theme.hairline, style: StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
            } else {
                shape.fill(theme.heatEmpty)
                if frac > 0 {
                    shape.fill(h.mineral.pigment.opacity(Heat.opacity(for: frac)))
                } else if resting {
                    Hatch(color: theme.textTertiary.opacity(0.35), spacing: 4).clipShape(shape)
                }
                if repaired {
                    shape.strokeBorder(Color.dsGold, lineWidth: 1)
                }
            }

            Text("\(dayNum)")
                .font(.dsMicro)
                .foregroundStyle(
                    isFuture ? theme.textTertiary.opacity(0.5)
                        : (frac >= 0.67 ? theme.canvas : theme.textPrimary)
                )
        }
        .frame(height: 40)
        .overlay(alignment: .topTrailing) {
            if hasNote {
                Circle().fill(theme.textSecondary).frame(width: 3, height: 3).padding(4)
            }
        }
        .overlay {
            if isToday {
                RoundedRectangle(cornerRadius: Radius.s + 2, style: .continuous)
                    .strokeBorder(theme.textPrimary, lineWidth: 1.25)
                    .padding(-2)
            }
        }
        .scaleEffect(selected ? 1.12 : 1)
        .zIndex(selected ? 2 : 0)
        .animation(Motion.press, value: selected)
        .onTapGesture {
            guard !isFuture else { return }
            Haptics.shared.play(.tick)
            withAnimation(Motion.settle) {
                inspectedDayOffset = selected ? nil : dayOffset
            }
        }
    }

    private func inspectedDayPopover(_ h: HabitSnapshot, dayOffset: Int) -> some View {
        let dt = Fmt.date(offset: dayOffset, from: store.referenceDate)
        let frac = store.fraction(h, day: dayOffset)
        let rawVal = store.raw(h, day: dayOffset)
        let valueText: String
        switch h.kind {
        case .check: valueText = frac >= 1 ? "已完成" : "未记录"
        case .quantity(let t, _, let u): valueText = "\(Fmt.number(rawVal)) / \(Fmt.number(t)) \(u)"
        case .checklist(let steps): valueText = "\(Int(rawVal)) / \(steps.count) 步"
        case .abstain: valueText = "坚持中"
        }

        return HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(Fmt.monthDay(dt)).font(.dsHabit).foregroundStyle(theme.textPrimary)
                    if store.isRepaired(h, day: dayOffset) {
                        Text("补卡").font(.dsMicro).foregroundStyle(Color.dsGold)
                    }
                }
                Text(valueText).font(.dsCaption).foregroundStyle(theme.textSecondary)
            }
            Spacer()
            if !h.kind.isAbstain {
                Button(frac >= 1 ? "撤销" : (dayOffset < 0 ? "补录" : "记录")) {
                    let outcome = withAnimation(Motion.reward) { store.act(h, day: dayOffset) }
                    Haptics.shared.play(outcome == .undone ? .thud : .tap)
                }
                .font(.dsCaption.weight(.medium))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .overlay { Capsule().strokeBorder(theme.hairline, lineWidth: 0.75) }
                .buttonStyle(.plain)
            }
            Button("日记") {
                Haptics.shared.play(.tick)
                journalDay = dayOffset
            }
            .font(.dsCaption.weight(.medium))
            .foregroundStyle(theme.textSecondary)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
        .padding(.top, Space.xs)
    }

    // MARK: - Charts (Swift Charts — 3 Types per Design Guide §8.5)

    /// 图表 1：习惯强度（平滑曲线 + 竖向指示线交互）
    private func strengthChart(_ h: HabitSnapshot) -> some View {
        let points = store.strength(of: h)
        let color = h.mineral.pigment
        let selectedPoint = selectedStrengthID.flatMap { id in
            points.min(by: { abs($0.id - id) < abs($1.id - id) })
        }

        return VStack(alignment: .leading, spacing: Space.xs) {
            if let sel = selectedPoint {
                HStack(spacing: 6) {
                    Text(Fmt.monthDay(sel.date)).font(.dsCaption).foregroundStyle(theme.textSecondary)
                    Text("\(Int(sel.value.rounded()))").font(.dsNumeric).foregroundStyle(theme.textPrimary)
                }
            }
            Chart {
                ForEach(points) { p in
                    AreaMark(x: .value("日", p.id), y: .value("强度", p.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(LinearGradient(colors: [color.opacity(0.20), color.opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("日", p.id), y: .value("强度", p.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                if let sel = selectedPoint {
                    RuleMark(x: .value("日", sel.id))
                        .foregroundStyle(theme.textTertiary.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    PointMark(x: .value("日", sel.id), y: .value("强度", sel.value))
                        .foregroundStyle(color)
                        .symbolSize(42)
                }
            }
            .chartYScale(domain: 0...100)
            .chartXAxis(.hidden)
            .chartXSelection(value: $selectedStrengthID)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, 50, 100]) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(theme.hairline)
                    AxisValueLabel()
                        .font(.dsMicro)
                        .foregroundStyle(theme.textTertiary)
                }
            }
            .frame(height: 150)
        }
    }

    /// 图表 2：月度完成率（柱状图 + 直接标注）
    private func monthlyBarChart(_ h: HabitSnapshot) -> some View {
        let rates = store.monthlyRates(of: h, months: 6)
        let color = h.mineral.pigment
        let selected = selectedMonthID.flatMap { id in rates.first { $0.label == id } }

        return VStack(alignment: .leading, spacing: Space.xs) {
            if let sel = selected {
                HStack(spacing: 6) {
                    Text("\(sel.year)年\(sel.label)").font(.dsCaption).foregroundStyle(theme.textSecondary)
                    Text("\(Int(sel.rate.rounded()))%").font(.dsNumeric).foregroundStyle(theme.textPrimary)
                    Text("· \(sel.completedDays) 天").font(.dsCaption).foregroundStyle(theme.textTertiary)
                }
            }
            Chart(rates) { item in
                BarMark(
                    x: .value("月", item.label),
                    y: .value("完成率", item.rate),
                    width: .fixed(22)
                )
                .foregroundStyle(selectedMonthID == nil || selectedMonthID == item.label
                                 ? color : color.opacity(0.35))
                .clipShape(UnevenRoundedRectangle(
                    topLeadingRadius: 5, bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0, topTrailingRadius: 5,
                    style: .continuous
                ))
            }
            .chartYScale(domain: 0...100)
            .chartXSelection(value: $selectedMonthID)
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.dsMicro)
                        .foregroundStyle(theme.textTertiary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, 50, 100]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(theme.hairline)
                    AxisValueLabel {
                        if let v = value.as(Int.self) {
                            Text("\(v)%").font(.dsMicro).foregroundStyle(theme.textTertiary)
                        }
                    }
                }
            }
            .frame(height: 132)
        }
    }

    /// 图表 3：时段分布点阵（分析最常完成打卡的时间段）
    private func timeOfDayChart(_ h: HabitSnapshot, points: [TimeOfDayPoint], summary: String?) -> some View {
        let color = h.mineral.pigment
        return VStack(alignment: .leading, spacing: Space.s) {
            if let summary {
                Text(summary)
                    .font(.dsCaption)
                    .foregroundStyle(theme.textSecondary)
            }
            Chart(points) { p in
                PointMark(
                    x: .value("记录", p.id),
                    y: .value("时段", p.hour)
                )
                .foregroundStyle(color.opacity(0.8))
                .symbolSize(28)
            }
            .chartYScale(domain: 0...24)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing, values: [6, 12, 18, 24]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(theme.hairline)
                    AxisValueLabel {
                        if let hVal = value.as(Int.self) {
                            Text(String(format: "%02d:00", hVal == 24 ? 0 : hVal))
                                .font(.dsMicro)
                                .foregroundStyle(theme.textTertiary)
                        }
                    }
                }
            }
            .frame(height: 120)
        }
    }

    // MARK: - Kintsugi Seams

    private func seams(_ h: HabitSnapshot) -> some View {
        let runs = store.runs(of: h)
        let relapses = store.relapses(of: h)
        return VStack(alignment: .leading, spacing: 0) {
            if h.kind.isAbstain {
                runRow(title: "这一段", detail: "\(store.abstainDays(h)) 天")
                if relapses.isEmpty, case .abstain(_, let prevBest) = h.kind, prevBest > 0 {
                    seam(seed: 2)
                    runRow(title: "上一段", detail: "\(prevBest) 天")
                } else {
                    ForEach(Array(relapses.enumerated()), id: \.element.id) { idx, rel in
                        seam(seed: UInt64(idx + 2))
                        VStack(alignment: .leading, spacing: 4) {
                            runRow(title: "\(Fmt.dotted(rel.occurredAt)) · 上一段", detail: "\(rel.previousDays) 天")
                            if !rel.reflection.isEmpty {
                                Text(rel.reflection)
                                    .font(.dsJournal)
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(.horizontal, Space.l)
                                    .padding(.bottom, Space.s)
                            }
                        }
                    }
                }
                Button {
                    Haptics.shared.play(.tick)
                    showingRelapseSheet = true
                } label: {
                    Text("记录一次破戒与复盘")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .overlay {
                            Capsule().strokeBorder(Color.dsGold.opacity(0.6), lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
            } else if runs.isEmpty {
                Text("还没有中断过。")
                    .font(.dsJournal.italic())
                    .foregroundStyle(theme.textTertiary)
                    .padding(.horizontal, Space.l)
            } else {
                ForEach(Array(runs.enumerated()), id: \.element.id) { i, run in
                    if i > 0 { seam(seed: UInt64(i)) }
                    runRow(
                        title: "\(Fmt.dotted(Fmt.date(offset: run.start, from: store.referenceDate))) — \(Fmt.dotted(Fmt.date(offset: run.end, from: store.referenceDate)))",
                        detail: "\(run.length) 天"
                    )
                }
            }
            Text("每一次中断，都被金线接住。")
                .font(.dsCaption)
                .foregroundStyle(theme.textTertiary)
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
        }
    }

    private func runRow(title: String, detail: String) -> some View {
        HStack {
            Text(title).font(.dsNumeric).foregroundStyle(theme.textPrimary)
            Spacer()
            Text(detail).font(.dsCaption).foregroundStyle(theme.textSecondary)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
    }

    private func seam(seed: UInt64) -> some View {
        KintsugiSeam(seed: seed + 11)
            .stroke(Color.dsGold, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            .frame(height: 6)
            .padding(.horizontal, Space.l)
    }

    // MARK: - Actions & Management

    private func actions(_ h: HabitSnapshot) -> some View {
        HStack(spacing: Space.s) {
            if !h.kind.isAbstain {
                InkButton(title: "开始专注", symbol: "timer") {
                    Haptics.shared.play(.tap)
                    focusing = true
                }
            }
            Button {
                Haptics.shared.play(.tick)
                journalDay = 0
            } label: {
                Text("记一笔")
                    .font(.dsHabit)
                    .foregroundStyle(theme.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.xxl)
    }

    private func managementFooter(_ h: HabitSnapshot) -> some View {
        VStack(spacing: 0) {
            Hairline().padding(.horizontal, Space.l).padding(.top, Space.xl)
            HStack(spacing: Space.l) {
                if !h.kind.isAbstain {
                    Button {
                        Haptics.shared.play(.tap)
                        withAnimation(Motion.settle) {
                            store.setHabitResting(h, resting: !h.isResting)
                        }
                    } label: {
                        Label(h.isResting ? "结束休息" : "休个假", systemImage: "moon.zzz")
                            .font(.dsCaption)
                            .foregroundStyle(h.isResting ? Color.dsGold : theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    Haptics.shared.play(.tap)
                    store.setArchived(h, archived: !h.isArchived)
                    dismiss()
                } label: {
                    Label(h.isArchived ? "恢复追踪" : "归档", systemImage: "archivebox")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    Haptics.shared.play(.tick)
                    showingDeleteConfirm = true
                } label: {
                    Text("删除")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsDestructive)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.m)
            .padding(.bottom, Space.xxl)
        }
    }

    // MARK: - Section Header Helper

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        section(title, content: content, trailing: { EmptyView() })
    }

    private func section<Content: View, Trailing: View>(
        _ title: String,
        @ViewBuilder content: () -> Content,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .center) {
                MicroLabel(title)
                Spacer()
                trailing()
            }
            .padding(.horizontal, Space.l)
            content()
        }
        .padding(.top, Space.xl)
    }
}

// MARK: - Gentle Kintsugi Relapse Sheet

private struct AbstainRelapseSheet: View {
    let habit: HabitSnapshot
    let currentDays: Int
    var onConfirm: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var reflection = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack {
                Text("用金线接住这一段")
                    .font(.dsDisplay)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                GlassIconButton(symbol: "xmark", label: "取消") { dismiss() }
            }

            KintsugiSeam(seed: 19)
                .stroke(Color.dsGold, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                .frame(height: 8)

            Text("上一段坚持了 \(currentDays) 天，它一直都在。")
                .font(.dsBody)
                .foregroundStyle(theme.textSecondary)

            ZStack(alignment: .topLeading) {
                if reflection.isEmpty {
                    Text("想记下些什么吗？（可选）")
                        .font(.dsJournal)
                        .foregroundStyle(theme.textTertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                }
                TextEditor(text: $reflection)
                    .font(.dsJournal)
                    .lineSpacing(8)
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(theme.textPrimary)
                    .frame(minHeight: 130)
            }

            Spacer()

            InkButton(title: "记下，重新开始") {
                onConfirm(reflection)
                dismiss()
            }
        }
        .padding(Space.l)
        .padding(.top, Space.s)
        .background(theme.elevated)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
    }
}
