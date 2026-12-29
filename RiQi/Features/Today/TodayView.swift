import SwiftUI
import RiQiCore
import RiQiDesign

/// 今日 · 地层
///
/// 一天是一块正在烧制的砖的剖面：每个习惯是一条通栏的"地层"。
/// 点按右侧圆圈完成打卡，点按地层其他位置直接进入习惯档案。
struct TodayView: View {
    @Bindable var store: HabitStore
    let zoom: Namespace.ID
    var onOpen: (HabitSnapshot) -> Void
    var onSettings: () -> Void
    var onJournal: (Int) -> Void

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isSnapshotting) private var snapshotting
    @State private var poetry = PoetryService.shared

    var body: some View {
        ZStack(alignment: .top) {
            Scroller {
                VStack(spacing: 0) {
                    TodayHeader(store: store, onSettings: onSettings, onJournal: onJournal)
                        .padding(.horizontal, Space.l)
                        .padding(.top, Space.xs)

                    if store.habits.isEmpty {
                        EmptyStrataState(onLoadSamples: {
                            Haptics.shared.play(.daDum)
                            withAnimation(Motion.settle) { store.loadSampleData() }
                        })
                        .padding(.top, Space.xxl)
                        .padding(.horizontal, Space.l)
                        .padding(.bottom, 160)
                    } else {
                        if store.isGlobalRest(day: store.selectedDay) {
                            RestDayBanner(onResume: {
                                Haptics.shared.play(.tap)
                                withAnimation(Motion.settle) {
                                    store.setGlobalRest(day: store.selectedDay, resting: false)
                                }
                            })
                        }

                        ForEach(HabitSnapshot.Period.allCases) { period in
                            let group = store.habits.filter { $0.period == period }
                            if !group.isEmpty {
                                PeriodMarker(period: period)
                                ForEach(group) { habit in
                                    StratumBand(
                                        habit: habit,
                                        fraction: store.fraction(habit),
                                        display: store.display(for: habit),
                                        rawValue: store.raw(habit),
                                        isResting: store.isResting(habit),
                                        isRepaired: store.isRepaired(habit, day: store.selectedDay),
                                        onCheckIn: { act(habit) },
                                        onOpen: { onOpen(habit) },
                                        onDragQuantity: habit.kind.isQuantity ? { value in
                                            dragSetQuantity(habit, value: value)
                                        } : nil
                                    )
                                    .matchedTransitionSource(id: habit.id, in: zoom)
                                }
                            }
                        }

                        PoetryEpigraph(poetry: poetry)
                            .padding(.top, Space.xxl)
                            .padding(.bottom, 150)
                    }
                }
            }

            if !snapshotting {
                LinearGradient(
                    colors: [theme.canvas, theme.canvas.opacity(0.85), theme.canvas.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 56)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
            }
        }
        .task {
            guard !snapshotting else { return }
            await poetry.loadTodayIfNeeded()
        }
    }

    private func act(_ habit: HabitSnapshot) {
        if habit.kind.isAbstain { onOpen(habit); return }
        if store.isResting(habit) || store.selectedDay > 0 {
            Haptics.shared.play(.thud)
            return
        }
        let undoing = store.fraction(habit) >= 1 && !habit.kind.isQuantity
        let anim: Animation? = reduceMotion ? .easeInOut(duration: 0.2) : (undoing ? Motion.settle : Motion.reward)
        let outcome = withAnimation(anim) { store.act(habit) }
        playOutcomeHaptic(outcome)
    }

    private func dragSetQuantity(_ habit: HabitSnapshot, value: Double) {
        let anim: Animation? = reduceMotion ? .easeInOut(duration: 0.2) : Motion.settle
        let outcome = withAnimation(anim) { store.setQuantity(habit, value: value) }
        switch outcome {
        case .perfectDay: Haptics.shared.play(.tiTiTum)
        case .goalReached: Haptics.shared.play(.daDum)
        case .undone: Haptics.shared.play(.thud)
        default: Haptics.shared.play(.drop)
        }
    }

    private func playOutcomeHaptic(_ outcome: HabitStore.Outcome) {
        switch outcome {
        case .completed: Haptics.shared.play(.tap)
        case .progressed(let p): Haptics.shared.play(.progress(p))
        case .goalReached: Haptics.shared.play(.daDum)
        case .undone: Haptics.shared.play(.thud)
        case .perfectDay: Haptics.shared.play(.tiTiTum)
        case .ignored: break
        }
    }
}

// MARK: - Header

private struct TodayHeader: View {
    @Bindable var store: HabitStore
    var onSettings: () -> Void
    var onJournal: (Int) -> Void

    @State private var shimmerPhase: CGFloat = -1
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var date: Date { Fmt.date(offset: store.selectedDay, from: store.referenceDate) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 6) {
                    Button { onJournal(store.selectedDay) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(Fmt.monthDay(date))
                                .font(.dsDate)
                                .foregroundStyle(theme.textPrimary)
                                .contentTransition(.numericText())
                            if store.hasJournal(day: store.selectedDay) {
                                Circle()
                                    .fill(theme.textSecondary)
                                    .frame(width: 4, height: 4)
                                    .offset(y: -4)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("打开这一天的日记")

                    statusLine
                }
                Spacer()
                GlassIconButton(symbol: "circle.lefthalf.filled", label: "外观与设置", action: onSettings)
            }
            .padding(.top, Space.m)

            WeekStrip(store: store, onJournal: onJournal)
        }
        .padding(.bottom, Space.xs)
        .onChange(of: store.perfectShimmerToken) { _, _ in
            guard !reduceMotion else { return }
            shimmerPhase = -0.6
            withAnimation(.easeInOut(duration: 0.6)) {
                shimmerPhase = 1.6
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        let day = store.selectedDay
        HStack(spacing: 6) {
            Text(Fmt.weekday(date))
            Text("·")
            if store.isGlobalRest(day: day) {
                Text("休息日，不计断卡")
                    .foregroundStyle(theme.textPrimary)
            } else if store.isPerfect(day: day) {
                Circle()
                    .fill(Color.dsGold)
                    .frame(width: 5, height: 5)
                    .transition(.scale.combined(with: .opacity))
                Text(day == 0 ? "今天，完整。" : "那天，完整。")
                    .foregroundStyle(theme.textPrimary)
                    .overlay {
                        if shimmerPhase > -0.5 && shimmerPhase < 1.5 {
                            LinearGradient(
                                colors: [.clear, Color.dsGold.opacity(0.65), .clear],
                                startPoint: UnitPoint(x: shimmerPhase - 0.3, y: 0.5),
                                endPoint: UnitPoint(x: shimmerPhase + 0.3, y: 0.5)
                            )
                            .mask(Text(day == 0 ? "今天，完整。" : "那天，完整。"))
                            .allowsHitTesting(false)
                        }
                    }
            } else if day < 0 {
                Text("补录中")
                Button("回到今天") {
                    Haptics.shared.play(.tick)
                    withAnimation(Motion.settle) {
                        store.selectedDay = 0
                        store.weekAnchorOffset = 0
                    }
                }
                .foregroundStyle(theme.textPrimary)
            } else if store.habits.isEmpty {
                Text("安静的一页")
            } else {
                Text("还剩 \(store.remaining(day: day)) 项")
                    .contentTransition(.numericText(countsDown: true))
            }
        }
        .font(.dsCaption)
        .foregroundStyle(theme.textSecondary)
        .animation(Motion.settle, value: store.isPerfect(day: day))
    }
}

/// 周历条：七块小砖。点选日期切换查看，再次点选已选中日期直接打开当日日记（无长按负担）。
private struct WeekStrip: View {
    @Bindable var store: HabitStore
    var onJournal: (Int) -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(store.weekOffsets(), id: \.self) { day in
                    let date = Fmt.date(offset: day, from: store.referenceDate)
                    let selected = store.selectedDay == day
                    VStack(spacing: 8) {
                        Text(Fmt.weekdayShort(date))
                            .font(.dsMicro)
                            .foregroundStyle(day == 0 ? theme.textPrimary : theme.textTertiary)
                        DayBrick(
                            layers: store.layers(day: day),
                            isToday: day == 0 && !selected,
                            isSelected: selected,
                            isPerfect: store.isPerfect(day: day),
                            isRepaired: store.isRepaired(day: day),
                            isResting: store.isGlobalRest(day: day),
                            isFuture: day > 0,
                            hasJournal: store.hasJournal(day: day)
                        )
                        .frame(width: 26, height: 34)
                        .padding(.bottom, 8)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard day <= 0 else { Haptics.shared.play(.thud); return }
                        if selected {
                            Haptics.shared.play(.tick)
                            onJournal(day)
                        } else {
                            Haptics.shared.play(.tick)
                            withAnimation(Motion.settle) { store.selectedDay = day }
                        }
                    }
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 28)
                    .onEnded { value in
                        guard abs(value.translation.width) > abs(value.translation.height) * 1.4 else { return }
                        if value.translation.width > 36 {
                            Haptics.shared.play(.tick)
                            withAnimation(Motion.settle) {
                                store.weekAnchorOffset -= 7
                            }
                        } else if value.translation.width < -36, store.weekAnchorOffset < 0 {
                            Haptics.shared.play(.tick)
                            withAnimation(Motion.settle) {
                                store.weekAnchorOffset = min(0, store.weekAnchorOffset + 7)
                            }
                        }
                    }
            )

            if store.weekAnchorOffset < 0 {
                HStack {
                    let week = store.weekOffsets()
                    if let first = week.first, let last = week.last {
                        Text("\(Fmt.dotted(Fmt.date(offset: first, from: store.referenceDate))) — \(Fmt.dotted(Fmt.date(offset: last, from: store.referenceDate)))")
                            .font(.dsMicro)
                            .foregroundStyle(theme.textTertiary)
                    }
                    Spacer()
                    Button("回到本周") {
                        Haptics.shared.play(.tick)
                        withAnimation(Motion.settle) {
                            store.weekAnchorOffset = 0
                            store.selectedDay = 0
                        }
                    }
                    .font(.dsMicro)
                    .foregroundStyle(theme.textSecondary)
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
                .transition(.opacity)
            }
        }
    }
}

// MARK: - Period / Rest Banner / Empty State / Epigraph

private struct PeriodMarker: View {
    let period: HabitSnapshot.Period
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            MicroLabel(period.title)
            Text(period.latin)
                .font(.dsSerif(size: 10, weight: .semibold))
                .tracking(1.6)
                .textCase(.uppercase)
                .foregroundStyle(theme.textTertiary.opacity(0.78))
            Spacer()
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.xl)
        .padding(.bottom, Space.xs)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

private struct RestDayBanner: View {
    var onResume: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: Space.s) {
            Image(systemName: "moon.zzz")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.dsGold)
            Text("这一天记为休息日，连胜与强度已妥善保留。")
                .font(.dsCaption)
                .foregroundStyle(theme.textSecondary)
            Spacer()
            Button("取消", action: onResume)
                .font(.dsCaption.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.s)
        .overlay {
            Hatch(color: theme.textTertiary.opacity(0.14), spacing: 6)
        }
        .overlay(alignment: .bottom) { Hairline() }
        .padding(.top, Space.m)
    }
}

/// 空状态极简几何插画：七块空砖排成一行，最后一块轻轻呼吸闪烁。
private struct EmptyStrataState: View {
    var onLoadSamples: () -> Void

    @State private var breathe = false
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Space.xl) {
            HStack(spacing: Space.s) {
                ForEach(0..<7, id: \.self) { idx in
                    let isLast = idx == 6
                    RoundedRectangle(cornerRadius: Radius.tileL, style: .continuous)
                        .fill(isLast ? Color.dsGold.opacity(breathe ? 0.34 : 0.14) : theme.heatEmpty)
                        .overlay {
                            if isLast {
                                RoundedRectangle(cornerRadius: Radius.tileL, style: .continuous)
                                    .strokeBorder(Color.dsGold.opacity(breathe ? 0.9 : 0.45), lineWidth: 1)
                            }
                        }
                        .frame(width: 28, height: 38)
                }
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                    breathe = true
                }
            }

            VStack(spacing: Space.xs) {
                Text("从一件小事开始。")
                    .font(.dsDisplay)
                    .foregroundStyle(theme.textPrimary)
                Text("点下方「＋」，砌下第一块砖。")
                    .font(.dsCaption)
                    .foregroundStyle(theme.textSecondary)
            }

            Button(action: onLoadSamples) {
                Text("装入示例习惯，看看一年后的墙")
                    .font(.dsCaption)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, 10)
                    .overlay {
                        Capsule().strokeBorder(theme.hairline, lineWidth: 0.75)
                    }
            }
            .buttonStyle(PressableStyle())
            .padding(.top, Space.xs)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.xxl)
    }
}

/// 古诗词题记（数据源：https://github.com/xenv/gushici → v1.jinrishici.com/all.json）。
/// 以 Noto Serif SC 思源宋体呈现于地层下方留白处，轻点可静静换一首。
private struct PoetryEpigraph: View {
    @Bindable var poetry: PoetryService
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            Haptics.shared.play(.tick)
            Task { await poetry.fetchNewVerse() }
        } label: {
            VStack(spacing: 14) {
                KintsugiSeam(seed: 3)
                    .stroke(Color.dsGold.opacity(0.85), lineWidth: 1)
                    .frame(width: 56, height: 6)

                Text(poetry.verse.content)
                    .font(.dsSerif(size: 16.5, weight: .medium))
                    .lineSpacing(8)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, Space.xl)
                    .id(poetry.verse.content)
                    .transition(.opacity)

                if !poetry.verse.attribution.isEmpty {
                    Text(poetry.verse.attribution)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textTertiary)
                        .id(poetry.verse.attribution)
                        .transition(.opacity)
                }

                Text("轻点换一首 · 双指捏合看整面墙")
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary.opacity(0.80))
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .animation(Motion.settle, value: poetry.verse)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("今日古诗词：\(poetry.verse.content)，\(poetry.verse.attribution)")
        .accessibilityHint("轻点换一首诗词")
    }
}
