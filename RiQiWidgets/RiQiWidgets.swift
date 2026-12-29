import AppIntents
import SwiftUI
import WidgetKit
import RiQiCore
import RiQiDesign

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
#endif

private extension MineralID {
    nonisolated var widgetMineral: Mineral {
        Mineral(rawValue: rawValue) ?? .celadon
    }
}

// MARK: - Interactive Widget App Intent (即时打卡，无需打开 App)

struct ToggleHabitWidgetIntent: AppIntent {
    static let title: LocalizedStringResource = "在桌面记录习惯"
    static let description = IntentDescription("直接从小组件完成或推进一项习惯。")

    @Parameter(title: "习惯 ID")
    var habitID: String

    init() {}
    init(habitID: UUID) { self.habitID = habitID.uuidString }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: habitID) else { return .result() }
        let todayKey = DayCalendar.dayKey(offset: 0)

        // 1. 入队待同步动作，供主 App 启动或后台唤醒时落盘 SwiftData
        WidgetBridge.enqueueAction(WidgetBridge.PendingWidgetAction(
            habitID: uuid,
            dayKey: todayKey,
            delta: nil
        ))

        // 2. 立即乐观更新共享快照，让桌面小组件毫秒级反馈
        if var payload = WidgetBridge.load(),
           let idx = payload.habits.firstIndex(where: { $0.id == uuid }) {
            var item = payload.habits[idx]
            switch item.kindCode {
            case "check":
                if item.currentValue > 0 {
                    item.currentValue = 0
                    item.fraction = 0
                } else {
                    item.currentValue = 1
                    item.fraction = 1
                    item.streak += 1
                }
            case "quantity":
                item.currentValue += max(1, item.stepValue)
                item.fraction = item.targetValue > 0 ? min(1, item.currentValue / item.targetValue) : 0
            case "checklist":
                if item.currentValue >= item.targetValue {
                    item.currentValue = 0
                    item.fraction = 0
                } else {
                    item.currentValue += 1
                    item.fraction = item.targetValue > 0 ? min(1, item.currentValue / item.targetValue) : 0
                }
            default:
                break
            }
            if !item.recent112Days.isEmpty {
                item.recent112Days[item.recent112Days.count - 1] = item.fraction
            }
            payload.habits[idx] = item
            let updatedLayers = payload.habits.filter { !$0.isResting }.map {
                WidgetSnapshotPayload.BrickLayerDTO(mineralID: $0.mineralID, amount: $0.fraction)
            }
            payload.todayLayers = updatedLayers
            if let todayWeekIdx = payload.week.firstIndex(where: { $0.isToday }) {
                payload.week[todayWeekIdx].layers = updatedLayers
                payload.week[todayWeekIdx].isPerfect = !updatedLayers.isEmpty && updatedLayers.allSatisfy { $0.amount >= 1 }
            }
            payload.updatedAt = .now
            WidgetBridge.save(payload)
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Single-Habit Configuration Entity

nonisolated struct WidgetHabitEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "习惯"
    static let defaultQuery = WidgetHabitQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

nonisolated struct WidgetHabitQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [WidgetHabitEntity] {
        let items = (WidgetBridge.load() ?? .sample).habits
        return items.filter { identifiers.contains($0.id) }.map { WidgetHabitEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [WidgetHabitEntity] {
        let items = (WidgetBridge.load() ?? .sample).habits
        return items.map { WidgetHabitEntity(id: $0.id, name: $0.name) }
    }

    func defaultResult() async -> WidgetHabitEntity? {
        guard let first = (WidgetBridge.load() ?? .sample).habits.first else { return nil }
        return WidgetHabitEntity(id: first.id, name: first.name)
    }
}

struct SingleHabitWidgetConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "选择习惯"
    static let description = IntentDescription("选择要在小组件中展示的习惯。")

    @Parameter(title: "习惯")
    var habit: WidgetHabitEntity?
}

// MARK: - Timeline Entries & Providers

nonisolated struct RiQiWidgetEntry: TimelineEntry {
    let date: Date
    let payload: WidgetSnapshotPayload
    let selectedHabitID: UUID?

    var selectedHabit: WidgetSnapshotPayload.HabitItemDTO? {
        if let id = selectedHabitID, let found = payload.habits.first(where: { $0.id == id }) {
            return found
        }
        return payload.habits.first
    }
}

nonisolated struct TodayOverviewProvider: TimelineProvider {
    func placeholder(in context: Context) -> RiQiWidgetEntry {
        RiQiWidgetEntry(date: .now, payload: .sample, selectedHabitID: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (RiQiWidgetEntry) -> Void) {
        let payload = WidgetBridge.load() ?? .sample
        completion(RiQiWidgetEntry(date: .now, payload: payload, selectedHabitID: nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RiQiWidgetEntry>) -> Void) {
        let payload = WidgetBridge.load() ?? .sample
        let entry = RiQiWidgetEntry(date: .now, payload: payload, selectedHabitID: nil)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

nonisolated struct SingleHabitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RiQiWidgetEntry {
        RiQiWidgetEntry(date: .now, payload: .sample, selectedHabitID: nil)
    }

    func snapshot(for configuration: SingleHabitWidgetConfigIntent, in context: Context) async -> RiQiWidgetEntry {
        let payload = WidgetBridge.load() ?? .sample
        return RiQiWidgetEntry(date: .now, payload: payload, selectedHabitID: configuration.habit?.id)
    }

    func timeline(for configuration: SingleHabitWidgetConfigIntent, in context: Context) async -> Timeline<RiQiWidgetEntry> {
        let payload = WidgetBridge.load() ?? .sample
        let entry = RiQiWidgetEntry(date: .now, payload: payload, selectedHabitID: configuration.habit?.id)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - Widget 1: 今日之砖 & 今日清单（小 / 中 / 大 / 锁屏圆 / 锁屏矩）

struct TodayBrickWidgetView: View {
    let entry: RiQiWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var theme: Theme { scheme == .dark ? .ink : .paper }
    private var todayLayers: [BrickLayer] {
        entry.payload.todayLayers.map { BrickLayer(mineral: $0.mineralID.widgetMineral, amount: $0.amount) }
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallBrick
            case .systemMedium:
                mediumChecklist
            case .systemLarge:
                largeWeekAndChecklist
            case .accessoryCircular:
                lockCircular
            case .accessoryRectangular:
                lockRectangular
            default:
                smallBrick
            }
        }
        .environment(\.theme, theme)
        .containerBackground(for: .widget) {
            if renderingMode == .fullColor {
                theme.surface
            } else {
                Color.clear
            }
        }
    }

    private var smallBrick: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MicroLabel("日砌")
                Spacer()
                Text(entry.date, format: .dateTime.day())
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary)
            }
            Spacer()
            HStack(alignment: .bottom) {
                DayBrick(
                    layers: todayLayers,
                    isPerfect: entry.payload.isPerfectToday,
                    cornerRadius: 10
                )
                .frame(width: 56, height: 72)
                .widgetAccentable()
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(entry.payload.doneCount)")
                        .font(.dsSerif(size: 44, weight: .medium, optical: .display, monospacedDigits: true))
                        .foregroundStyle(theme.textPrimary)
                    Text("/ \(entry.payload.totalCount) 项")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
    }

    /// 中号：今日清单 ≤ 4 项（设计指南 §9.1），每行支持一键交互打卡。
    private var mediumChecklist: some View {
        let items = entry.payload.habits.filter { !$0.isResting }
        let shown = Array(items.prefix(4))
        let overflow = max(0, items.count - shown.count)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                MicroLabel("今日")
                Spacer()
                if entry.payload.isPerfectToday {
                    HStack(spacing: 4) {
                        Circle().fill(Color.dsGold).frame(width: 4, height: 4)
                        Text("今天，完整。").font(.dsMicro).foregroundStyle(theme.textSecondary)
                    }
                } else {
                    Text("还剩 \(max(0, entry.payload.totalCount - entry.payload.doneCount)) 项")
                        .font(.dsMicro)
                        .foregroundStyle(theme.textTertiary)
                }
            }
            .padding(.bottom, 8)

            VStack(spacing: 6) {
                ForEach(shown) { item in
                    interactiveHabitRow(item)
                }
            }

            if overflow > 0 {
                Spacer(minLength: 2)
                Text("还有 \(overflow) 项")
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    /// 大号：顶部本周七砖周历 + 今日交互清单（设计指南 §9.1）。
    private var largeWeekAndChecklist: some View {
        let items = entry.payload.habits.filter { !$0.isResting }
        let shown = Array(items.prefix(6))
        let overflow = max(0, items.count - shown.count)

        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(DayCalendar.monthDay(entry.date))
                    .font(.dsSection)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                if entry.payload.isPerfectToday {
                    HStack(spacing: 4) {
                        Circle().fill(Color.dsGold).frame(width: 5, height: 5)
                        Text("今天，完整。").font(.dsCaption).foregroundStyle(theme.textPrimary)
                    }
                } else {
                    Text("\(entry.payload.doneCount) / \(entry.payload.totalCount)")
                        .font(.dsNumeric)
                        .foregroundStyle(theme.textSecondary)
                }
            }

            HStack(spacing: 6) {
                ForEach(entry.payload.week, id: \.dayKey) { day in
                    VStack(spacing: 4) {
                        Text(day.weekdayShort)
                            .font(.dsMicro)
                            .foregroundStyle(day.isToday ? theme.textPrimary : theme.textTertiary)
                        DayBrick(
                            layers: day.layers.map { BrickLayer(mineral: $0.mineralID.widgetMineral, amount: $0.amount) },
                            isToday: day.isToday,
                            isPerfect: day.isPerfect,
                            isRepaired: day.isRepaired,
                            isResting: day.isResting,
                            isFuture: day.isFuture,
                            cornerRadius: 5,
                            perfectDotOffset: 7
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .padding(.bottom, 6)
                    }
                }
            }

            Hairline()

            VStack(spacing: 8) {
                ForEach(shown) { item in
                    interactiveHabitRow(item)
                }
            }

            if overflow > 0 {
                Text("还有 \(overflow) 项")
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
    }

    private func interactiveHabitRow(_ item: WidgetSnapshotPayload.HabitItemDTO) -> some View {
        let mineral = item.mineralID.widgetMineral
        let done = item.fraction >= 1
        return HStack(spacing: 10) {
            Image(systemName: item.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(mineral.pigment)
                .frame(width: 20)
                .widgetAccentable()

            Text(item.name)
                .font(.dsCaption.weight(.medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if item.kindCode == "quantity" {
                Text("\(DayCalendar.number(item.currentValue))/\(DayCalendar.number(item.targetValue))")
                    .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(theme.textSecondary)
            }

            Button(intent: ToggleHabitWidgetIntent(habitID: item.id)) {
                ZStack {
                    Circle()
                        .fill(done ? mineral.pigment : Color.clear)
                        .overlay {
                            if !done {
                                Circle().strokeBorder(theme.textTertiary.opacity(0.45), lineWidth: 1.25)
                            }
                        }
                    if done {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.canvas)
                    } else if item.kindCode == "quantity" {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .frame(width: 22, height: 22)
                .widgetAccentable()
            }
            .buttonStyle(.plain)
        }
    }

    /// 锁屏圆形：今日完成度环 + `3/5`（设计指南 §9.1）。
    private var lockCircular: some View {
        let total = max(1, entry.payload.totalCount)
        let progress = Double(entry.payload.doneCount) / Double(total)
        return ZStack {
            AccessoryWidgetBackground()
            Circle()
                .stroke(Color.primary.opacity(0.22), lineWidth: 4)
                .padding(3)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(3)
            Text("\(entry.payload.doneCount)/\(entry.payload.totalCount)")
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
        }
    }

    /// 锁屏矩形：下一项待办习惯 + 交互打卡按钮（设计指南 §9.1）。
    private var lockRectangular: some View {
        let next = entry.payload.habits.first { !$0.isResting && $0.fraction < 1 }
        return HStack(spacing: 8) {
            if let next {
                VStack(alignment: .leading, spacing: 2) {
                    Text("日砌 · 下一项")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(next.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text("连续 \(next.streak) 天")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(intent: ToggleHabitWidgetIntent(habitID: next.id)) {
                    Image(systemName: "circle")
                        .font(.system(size: 22, weight: .regular))
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("日砌")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("今天，完整。")
                        .font(.system(size: 15, weight: .medium))
                }
                Spacer()
            }
        }
    }
}

struct TodayBrickWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayBrick", provider: TodayOverviewProvider()) { entry in
            TodayBrickWidgetView(entry: entry)
        }
        .configurationDisplayName("今日 · 日砌")
        .description("小号看今日之砖，中号与大号直接在桌面打卡。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - Widget 2: 单习惯大圆钮 & 单习惯 16 周热力图（小 / 中）

struct SingleHabitWidgetView: View {
    let entry: RiQiWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var theme: Theme { scheme == .dark ? .ink : .paper }

    var body: some View {
        Group {
            if let habit = entry.selectedHabit {
                switch family {
                case .systemMedium:
                    mosaicView(habit)
                default:
                    singleSmall(habit)
                }
            } else {
                Text("在日砌添加第一个习惯")
                    .font(.dsCaption)
                    .foregroundStyle(theme.textSecondary)
            }
        }
        .environment(\.theme, theme)
        .containerBackground(for: .widget) {
            if renderingMode == .fullColor {
                theme.surface
            } else {
                Color.clear
            }
        }
    }

    /// 小号单习惯：大交互圆钮 + SF Rounded 连胜数（设计指南 §9.1）。
    private func singleSmall(_ h: WidgetSnapshotPayload.HabitItemDTO) -> some View {
        let mineral = h.mineralID.widgetMineral
        let done = h.fraction >= 1

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: h.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(mineral.pigment)
                    .widgetAccentable()
                Text(h.name)
                    .font(.dsCaption.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer()
            }

            Spacer()

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(h.streak)")
                        .font(.dsSerif(size: 46, weight: .medium, optical: .display, monospacedDigits: true))
                        .foregroundStyle(theme.textPrimary)
                    Text("天连续")
                        .font(.dsMicro)
                        .foregroundStyle(theme.textTertiary)
                }

                Spacer()

                Button(intent: ToggleHabitWidgetIntent(habitID: h.id)) {
                    ZStack {
                        Circle()
                            .fill(done ? mineral.pigment : mineral.pigment.opacity(0.16))
                        Image(systemName: done ? "checkmark" : (h.kindCode == "quantity" ? "plus" : "circle"))
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(done ? theme.canvas : mineral.pigment)
                    }
                    .frame(width: 48, height: 48)
                    .widgetAccentable()
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// 中号单习惯热力图：近 16 周纯粹马赛克，无多余装饰（设计指南 §9.1）。
    private func mosaicView(_ h: WidgetSnapshotPayload.HabitItemDTO) -> some View {
        let mineral = h.mineralID.widgetMineral
        let count = h.recent112Days.count
        let cells: [MosaicCell] = (0..<count).map { i in
            let isRest = i < h.recent112Resting.count ? h.recent112Resting[i] : false
            let isRep = i < h.recent112Repaired.count ? h.recent112Repaired[i] : false
            if isRest { return MosaicCell(.resting) }
            return MosaicCell(.value(h.recent112Days[i]), repaired: isRep)
        }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(h.name)
                    .font(.dsCaption.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text("连续 \(h.streak) 天")
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                HabitMosaic(cells: cells, mineral: mineral, tile: 11, gap: 3)
                    .widgetAccentable()
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
        }
    }
}

struct SingleHabitWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "SingleHabit",
            intent: SingleHabitWidgetConfigIntent.self,
            provider: SingleHabitProvider()
        ) { entry in
            SingleHabitWidgetView(entry: entry)
        }
        .configurationDisplayName("单习惯 · 热力与打卡")
        .description("小号一键打卡与连胜，中号呈现近 16 周马赛克。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Live Activity & Dynamic Island (设计指南 §9.2)

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            let mineral = context.attributes.mineralID.widgetMineral
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Image(systemName: context.attributes.symbol)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(mineral.pigment)
                        .symbolEffect(.pulse, isActive: !context.state.isPaused)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.habitName)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(context.state.isPaused ? "已暂停 · \(context.state.modeTitle)" : context.state.modeTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    timerLabel(context: context)
                        .font(.system(size: 26, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 88, alignment: .trailing)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.14))
                        Capsule()
                            .fill(mineral.pigment)
                            .frame(width: geo.size.width * max(0.03, context.state.progress))
                    }
                }
                .frame(height: 3)
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.84))
            .activitySystemActionForegroundColor(mineral.pigment)
        } dynamicIsland: { context in
            let mineral = context.attributes.mineralID.widgetMineral
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: context.attributes.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(mineral.pigment)
                            .symbolEffect(.pulse, isActive: !context.state.isPaused)
                        Text(context.attributes.habitName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timerLabel(context: context)
                        .font(.system(size: 20, weight: .medium, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .frame(width: 68, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 5) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.18))
                                Capsule()
                                    .fill(mineral.pigment)
                                    .frame(width: geo.size.width * max(0.04, context.state.progress))
                            }
                        }
                        .frame(height: 3)
                        HStack {
                            Text(context.state.isPaused ? "已暂停" : context.state.modeTitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("日砌")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: context.attributes.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(mineral.pigment)
                    .symbolEffect(.pulse, isActive: !context.state.isPaused)
                    .frame(width: 16, height: 16)
            } compactTrailing: {
                // 固定紧凑宽度 + 隐藏无效小时位，避免灵动岛紧凑药丸被倒计时控件拉得过长
                timerLabel(context: context)
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(width: 38, alignment: .trailing)
            } minimal: {
                ZStack {
                    Circle().stroke(mineral.pigment.opacity(0.28), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: max(0.08, context.state.progress))
                        .stroke(mineral.pigment, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .padding(2)
            }
        }
    }

    @ViewBuilder
    private func timerLabel(context: ActivityViewContext<FocusActivityAttributes>) -> some View {
        if context.state.isPaused {
            let secs = context.attributes.isStopwatch
                ? context.state.elapsedSeconds
                : max(0, context.state.targetSeconds - context.state.elapsedSeconds)
            Text(DayCalendar.clock(TimeInterval(secs)))
        } else if let endDate = context.state.endDate, !context.attributes.isStopwatch {
            let showsHours = endDate.timeIntervalSince(context.state.startedAt) >= 3600
            Text(timerInterval: context.state.startedAt...endDate, pauseTime: nil, countsDown: true, showsHours: showsHours)
        } else {
            Text(context.state.startedAt, style: .timer)
        }
    }
}
#endif

// MARK: - iOS 26 Control Center Widget

#if os(iOS) && !targetEnvironment(macCatalyst)
struct QuickCheckNextIntent: AppIntent {
    static let title: LocalizedStringResource = "快捷打卡下一项"
    func perform() async throws -> some IntentResult {
        if let next = WidgetBridge.load()?.habits.first(where: { !$0.isResting && $0.fraction < 1 }) {
            _ = try await ToggleHabitWidgetIntent(habitID: next.id).perform()
        }
        return .result()
    }
}

struct QuickCheckControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "app.riqi.control.quickcheck") {
            ControlWidgetButton(action: QuickCheckNextIntent()) {
                Label("日砌打卡", systemImage: "checkmark.circle")
            }
        }
        .displayName("日砌快捷打卡")
        .description("在控制中心一键完成下一项待办习惯。")
    }
}
#endif

// MARK: - Widget Bundle

@main
struct RiQiWidgetsBundle: WidgetBundle {
    init() {
        RiQiFonts.registerIfNeeded()
    }

    var body: some Widget {
        TodayBrickWidget()
        SingleHabitWidget()
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        FocusLiveActivityWidget()
        #endif
        #if os(iOS) && !targetEnvironment(macCatalyst)
        QuickCheckControlWidget()
        #endif
    }
}
