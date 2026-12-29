import AppIntents
import Foundation
import WidgetKit
import RiQiCore

/// Siri、快捷指令与聚焦搜索实体。
nonisolated struct HabitAppEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "习惯"
    static let defaultQuery = HabitEntityQuery()

    var id: UUID
    var name: String
    var symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            image: .init(systemName: symbol)
        )
    }
}

nonisolated struct HabitEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [HabitAppEntity] {
        let items = WidgetBridge.load()?.habits ?? []
        return items
            .filter { identifiers.contains($0.id) }
            .map { HabitAppEntity(id: $0.id, name: $0.name, symbol: $0.symbol) }
    }

    func suggestedEntities() async throws -> [HabitAppEntity] {
        let items = WidgetBridge.load()?.habits ?? []
        return items.map { HabitAppEntity(id: $0.id, name: $0.name, symbol: $0.symbol) }
    }
}

/// 快捷指令 / Siri：完成一项习惯。
struct CheckInHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "在日砌打卡"
    static let description = IntentDescription("记录今天完成或推进一项习惯。")

    @Parameter(title: "习惯")
    var habit: HabitAppEntity

    init() {}
    init(habit: HabitAppEntity) { self.habit = habit }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let todayKey = DayCalendar.dayKey(offset: 0)
        let habitID = habit.id
        let habitName = habit.name
        let handled = await MainActor.run { () -> Bool in
            if let store = NotificationManager.shared.activeStore,
               let live = store.habit(id: habitID) {
                store.act(live, day: 0)
                return true
            }
            return false
        }
        if !handled {
            WidgetBridge.enqueueAction(WidgetBridge.PendingWidgetAction(
                habitID: habitID,
                dayKey: todayKey,
                delta: nil
            ))
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result(dialog: "已为你记下「\(habitName)」。")
    }
}

/// 快捷指令 / Siri：为量化习惯增加数值。
struct LogQuantityHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "记录量化数值"
    static let description = IntentDescription("为量化习惯增加指定数值，例如喝水 250 ml。")

    @Parameter(title: "习惯")
    var habit: HabitAppEntity

    @Parameter(title: "增加数值", default: 1)
    var amount: Double

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let todayKey = DayCalendar.dayKey(offset: 0)
        let delta = max(0, amount)
        let habitID = habit.id
        let habitName = habit.name
        let handled = await MainActor.run { () -> Bool in
            if let store = NotificationManager.shared.activeStore,
               let live = store.habit(id: habitID) {
                store.setQuantity(live, value: store.raw(live, day: 0) + delta, day: 0)
                return true
            }
            return false
        }
        if !handled {
            WidgetBridge.enqueueAction(WidgetBridge.PendingWidgetAction(
                habitID: habitID,
                dayKey: todayKey,
                delta: delta
            ))
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result(dialog: "已为「\(habitName)」记入 \(DayCalendar.number(delta))。")
    }
}

/// 快捷指令 / Siri：询问今日进度。
struct TodaySummaryIntent: AppIntent {
    static let title: LocalizedStringResource = "查看今日日砌进度"
    static let description = IntentDescription("了解今天还剩几项习惯。")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let payload = WidgetBridge.load(), payload.totalCount > 0 else {
            return .result(dialog: "今天还没有待记录的习惯。")
        }
        let remaining = max(0, payload.totalCount - payload.doneCount)
        if remaining == 0 {
            return .result(dialog: "今天，完整。")
        }
        return .result(dialog: "已完成 \(payload.doneCount) 项，还剩 \(remaining) 项。")
    }
}

/// 快捷指令 / Siri：打开日砌进入专注。
struct OpenFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "开始日砌专注"
    static let description = IntentDescription("打开日砌并进入专注表盘。")
    static let openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            NotificationCenter.default.post(name: .riqiOpenFocus, object: nil)
        }
        return .result()
    }
}

extension Notification.Name {
    nonisolated static let riqiOpenFocus = Notification.Name("app.riqi.openFocus")
}

struct RiQiShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckInHabitIntent(),
            phrases: [
                "在\(.applicationName)打卡",
                "用\(.applicationName)记录习惯"
            ],
            shortTitle: "日砌打卡",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: TodaySummaryIntent(),
            phrases: [
                "今天\(.applicationName)还剩几项",
                "查看\(.applicationName)今日进度"
            ],
            shortTitle: "今日进度",
            systemImageName: "square.grid.2x2"
        )
        AppShortcut(
            intent: OpenFocusIntent(),
            phrases: [
                "用\(.applicationName)开始专注",
                "打开\(.applicationName)专注计时"
            ],
            shortTitle: "开始专注",
            systemImageName: "timer"
        )
    }
}
