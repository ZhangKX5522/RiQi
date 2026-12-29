import Foundation
import RiQiCore
import RiQiDesign

// MARK: - Mineral ↔ MineralID 桥接

public extension Mineral {
    nonisolated var coreID: MineralID {
        MineralID(rawValue: rawValue) ?? .celadon
    }

    nonisolated init(coreID: MineralID) {
        self = Mineral(rawValue: coreID.rawValue) ?? .celadon
    }
}

public extension MineralID {
    nonisolated var designMineral: Mineral {
        Mineral(coreID: self)
    }
}

// MARK: - HabitSnapshot（UI 层与 SwiftData 仓库之间的不可变契约）

nonisolated struct HabitSnapshot: Identifiable, Hashable, Sendable {
    typealias Kind = HabitKind
    typealias Period = HabitPeriod

    var id: UUID
    var name: String
    var symbol: String
    var mineral: Mineral
    var kind: HabitKind
    var period: HabitPeriod
    var schedule: HabitSchedule
    var noteLabel: String
    var sortOrder: Int
    var streak: Int
    var bestStreak: Int
    var isResting: Bool
    var isArchived: Bool
    var createdAt: Date
    var reminder: ReminderConfig
    var healthMetric: HealthMetricKind
    var locationTrigger: LocationTriggerConfig?

    init(
        id: UUID = UUID(),
        name: String,
        symbol: String,
        mineral: Mineral,
        kind: HabitKind,
        period: HabitPeriod,
        schedule: HabitSchedule = .daily,
        noteLabel: String = "",
        sortOrder: Int = 0,
        streak: Int = 0,
        bestStreak: Int = 0,
        isResting: Bool = false,
        isArchived: Bool = false,
        createdAt: Date = .now,
        reminder: ReminderConfig = ReminderConfig(),
        healthMetric: HealthMetricKind = .none,
        locationTrigger: LocationTriggerConfig? = nil
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.mineral = mineral
        self.kind = kind
        self.period = period
        self.schedule = schedule
        self.noteLabel = noteLabel
        self.sortOrder = sortOrder
        self.streak = streak
        self.bestStreak = bestStreak
        self.isResting = isResting
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.reminder = reminder
        self.healthMetric = healthMetric
        self.locationTrigger = locationTrigger
    }

    /// 人类可读的周期/备注描述，如「10 分钟」「每周 3 次」「每天」。
    var cadence: String {
        if !noteLabel.isEmpty { return noteLabel }
        if kind.isAbstain { return "戒除" }
        return schedule.descriptionText
    }

    /// 完整的周期文字（用于档案封面与编辑页）。
    var fullCadence: String {
        if kind.isAbstain { return "戒除" }
        if noteLabel.isEmpty { return schedule.descriptionText }
        if schedule == .daily { return noteLabel }
        return "\(noteLabel) · \(schedule.descriptionText)"
    }
}
