import Foundation
import SwiftData

/// SwiftData 持久化模型 —— 全量遵循 CloudKit 私有数据库约束：
/// - 所有非可选属性均提供默认值
/// - 不使用 `@Attribute(.unique)`
/// - 所有关系均为可选并声明 inverse
@Model
public final class HabitRecord {
    public var id: UUID = UUID()
    public var name: String = ""
    public var symbol: String = "leaf"
    public var mineralRaw: String = MineralID.celadon.rawValue
    public var kindRaw: String = "check"
    public var targetValue: Double = 1
    public var stepValue: Double = 1
    public var unit: String = ""
    public var checklistStepsData: Data?
    public var abstainSince: Date?
    public var abstainPreviousBest: Int = 0
    public var periodRaw: String = HabitPeriod.allDay.rawValue
    public var scheduleData: Data?
    public var noteLabel: String = ""
    public var sortOrder: Int = 0
    public var isResting: Bool = false
    public var isArchived: Bool = false
    public var createdAt: Date = Date()
    public var reminderEnabled: Bool = false
    public var reminderHour: Int = 9
    public var reminderMinute: Int = 0
    public var reminderMessage: String = ""
    public var healthMetricRaw: String = HealthMetricKind.none.rawValue
    public var locationTriggerData: Data?

    @Relationship(deleteRule: .cascade, inverse: \HabitEntry.habit)
    public var entries: [HabitEntry]? = []

    @Relationship(deleteRule: .cascade, inverse: \AbstainRelapse.habit)
    public var relapses: [AbstainRelapse]? = []

    @Relationship(deleteRule: .cascade, inverse: \HabitVacation.habit)
    public var vacations: [HabitVacation]? = []

    @Relationship(deleteRule: .cascade, inverse: \FocusSession.habit)
    public var focusSessions: [FocusSession]? = []

    public init(
        id: UUID = UUID(),
        name: String = "",
        symbol: String = "leaf",
        mineralID: MineralID = .celadon,
        kind: HabitKind = .check,
        period: HabitPeriod = .allDay,
        schedule: HabitSchedule = .daily,
        noteLabel: String = "",
        sortOrder: Int = 0,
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
        self.mineralRaw = mineralID.rawValue
        self.periodRaw = period.rawValue
        self.noteLabel = noteLabel
        self.sortOrder = sortOrder
        self.isResting = isResting
        self.isArchived = isArchived
        self.createdAt = createdAt
        self.reminderEnabled = reminder.enabled
        self.reminderHour = reminder.hour
        self.reminderMinute = reminder.minute
        self.reminderMessage = reminder.message
        self.healthMetricRaw = healthMetric.rawValue
        self.applyKind(kind)
        self.applySchedule(schedule)
        self.applyLocationTrigger(locationTrigger)
    }

    public var mineralID: MineralID {
        get { MineralID(rawValue: mineralRaw) ?? .celadon }
        set { mineralRaw = newValue.rawValue }
    }

    public var period: HabitPeriod {
        get { HabitPeriod(rawValue: periodRaw) ?? .allDay }
        set { periodRaw = newValue.rawValue }
    }

    public var healthMetric: HealthMetricKind {
        get { HealthMetricKind(rawValue: healthMetricRaw) ?? .none }
        set { healthMetricRaw = newValue.rawValue }
    }

    public var reminder: ReminderConfig {
        get {
            ReminderConfig(
                enabled: reminderEnabled,
                hour: reminderHour,
                minute: reminderMinute,
                message: reminderMessage
            )
        }
        set {
            reminderEnabled = newValue.enabled
            reminderHour = newValue.hour
            reminderMinute = newValue.minute
            reminderMessage = newValue.message
        }
    }

    public var kind: HabitKind {
        get {
            switch kindRaw {
            case "quantity":
                return .quantity(target: max(0.01, targetValue), step: max(0.01, stepValue), unit: unit)
            case "checklist":
                let steps = (try? checklistStepsData.flatMap {
                    try JSONDecoder().decode([String].self, from: $0)
                }) ?? []
                return .checklist(steps: steps.isEmpty ? ["第一步"] : steps)
            case "abstain":
                return .abstain(since: abstainSince ?? createdAt, previousBest: abstainPreviousBest)
            default:
                return .check
            }
        }
        set { applyKind(newValue) }
    }

    public func applyKind(_ kind: HabitKind) {
        kindRaw = kind.kindCode
        switch kind {
        case .check:
            targetValue = 1
            stepValue = 1
            unit = ""
            checklistStepsData = nil
            abstainSince = nil
        case .quantity(let target, let step, let u):
            targetValue = max(0.01, target)
            stepValue = max(0.01, step)
            unit = u
            checklistStepsData = nil
            abstainSince = nil
        case .checklist(let steps):
            let cleaned = steps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            checklistStepsData = try? JSONEncoder().encode(cleaned.isEmpty ? ["第一步"] : cleaned)
            targetValue = Double(max(1, cleaned.count))
            stepValue = 1
            unit = ""
            abstainSince = nil
        case .abstain(let since, let previousBest):
            abstainSince = since
            abstainPreviousBest = max(0, previousBest)
            targetValue = 1
            stepValue = 1
            unit = "天"
            checklistStepsData = nil
        }
    }

    public var schedule: HabitSchedule {
        get {
            guard let data = scheduleData,
                  let decoded = try? JSONDecoder().decode(HabitSchedule.self, from: data) else {
                return .daily
            }
            return decoded
        }
        set { applySchedule(newValue) }
    }

    public func applySchedule(_ schedule: HabitSchedule) {
        scheduleData = try? JSONEncoder().encode(schedule)
    }

    public var locationTrigger: LocationTriggerConfig? {
        get {
            guard let data = locationTriggerData else { return nil }
            return try? JSONDecoder().decode(LocationTriggerConfig.self, from: data)
        }
        set { applyLocationTrigger(newValue) }
    }

    public func applyLocationTrigger(_ config: LocationTriggerConfig?) {
        if let config {
            locationTriggerData = try? JSONEncoder().encode(config)
        } else {
            locationTriggerData = nil
        }
    }
}

/// 单个习惯在某一日的打卡记录。
@Model
public final class HabitEntry {
    public var id: UUID = UUID()
    /// 规范日历键 `"yyyy-MM-dd"`
    public var dayKey: String = ""
    public var value: Double = 0
    /// 清单步骤位掩码（支持逐项勾选与顺序点亮）
    public var completedStepsMask: Int = 0
    /// 是否事后补卡（触发金缮金内描边）
    public var isRepaired: Bool = false
    /// 实际完成时间戳（用于时段规律洞察）
    public var completedAt: Date?
    public var updatedAt: Date = Date()
    public var habit: HabitRecord?

    public init(
        id: UUID = UUID(),
        dayKey: String = "",
        value: Double = 0,
        completedStepsMask: Int = 0,
        isRepaired: Bool = false,
        completedAt: Date? = nil,
        updatedAt: Date = .now,
        habit: HabitRecord? = nil
    ) {
        self.id = id
        self.dayKey = dayKey
        self.value = value
        self.completedStepsMask = completedStepsMask
        self.isRepaired = isRepaired
        self.completedAt = completedAt
        self.updatedAt = updatedAt
        self.habit = habit
    }
}

/// 单日轻量日记、照片与全天休息标记。
@Model
public final class DayNote {
    public var id: UUID = UUID()
    public var dayKey: String = ""
    public var text: String = ""
    @Attribute(.externalStorage)
    public var photoData: Data?
    /// 全天休息模式（生病/旅行等，保护所有习惯连胜）
    public var isGlobalRest: Bool = false
    public var updatedAt: Date = Date()

    public init(
        id: UUID = UUID(),
        dayKey: String = "",
        text: String = "",
        photoData: Data? = nil,
        isGlobalRest: Bool = false,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.dayKey = dayKey
        self.text = text
        self.photoData = photoData
        self.isGlobalRest = isGlobalRest
        self.updatedAt = updatedAt
    }
}

/// 戒除类习惯的破戒复盘记录（金缮叙事：保留历史，而非清零惩罚）。
@Model
public final class AbstainRelapse {
    public var id: UUID = UUID()
    public var occurredAt: Date = Date()
    public var previousDays: Int = 0
    public var reflection: String = ""
    public var habit: HabitRecord?

    public init(
        id: UUID = UUID(),
        occurredAt: Date = .now,
        previousDays: Int = 0,
        reflection: String = "",
        habit: HabitRecord? = nil
    ) {
        self.id = id
        self.occurredAt = occurredAt
        self.previousDays = max(0, previousDays)
        self.reflection = reflection
        self.habit = habit
    }
}

/// 习惯级假期 / 休息时间段（不破坏连胜与习惯强度）。
@Model
public final class HabitVacation {
    public var id: UUID = UUID()
    public var startDayKey: String = ""
    public var endDayKey: String?
    public var reason: String = ""
    public var habit: HabitRecord?

    public init(
        id: UUID = UUID(),
        startDayKey: String = "",
        endDayKey: String? = nil,
        reason: String = "",
        habit: HabitRecord? = nil
    ) {
        self.id = id
        self.startDayKey = startDayKey
        self.endDayKey = endDayKey
        self.reason = reason
        self.habit = habit
    }
}

/// 专注计时会话记录。
@Model
public final class FocusSession {
    public var id: UUID = UUID()
    public var dayKey: String = ""
    public var startedAt: Date = Date()
    public var durationSeconds: Int = 0
    public var modeRaw: String = FocusModeKind.pomodoro.rawValue
    public var habit: HabitRecord?

    public init(
        id: UUID = UUID(),
        dayKey: String = "",
        startedAt: Date = .now,
        durationSeconds: Int = 0,
        mode: FocusModeKind = .pomodoro,
        habit: HabitRecord? = nil
    ) {
        self.id = id
        self.dayKey = dayKey
        self.startedAt = startedAt
        self.durationSeconds = max(0, durationSeconds)
        self.modeRaw = mode.rawValue
        self.habit = habit
    }

    public var mode: FocusModeKind {
        FocusModeKind(rawValue: modeRaw) ?? .pomodoro
    }
}

/// SwiftData Schema 与容器工厂。
nonisolated public enum RiQiModelContainer {
    public static let appGroupIdentifier = "group.app.riqi.tessera"
    public static let cloudKitContainerIdentifier = "iCloud.app.riqi.tessera"
    public static let cloudSyncPreferenceKey = "riqi.cloudSyncEnabled"

    public static var schema: Schema {
        Schema([
            HabitRecord.self,
            HabitEntry.self,
            DayNote.self,
            AbstainRelapse.self,
            HabitVacation.self,
            FocusSession.self
        ])
    }

    /// 创建 SwiftData 容器。
    /// - 生产环境优先使用 App Group + iCloud 私有数据库（若用户开启同步且签名具备权限）。
    /// - 若运行在无签名开发构建、Mac Catalyst 快照或单元测试环境，自动优雅降级为本地容器，绝不崩溃。
    public static func make(
        inMemory: Bool = false,
        useCloudKit: Bool? = nil,
        storeURL: URL? = nil
    ) throws -> ModelContainer {
        if inMemory {
            let config = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
            return try ModelContainer(for: schema, configurations: [config])
        }

        let cloudEnabled = useCloudKit ?? UserDefaults.standard.bool(forKey: cloudSyncPreferenceKey)
        let resolvedURL = storeURL ?? preferredStoreURL()

        if cloudEnabled {
            let cloudConfig = ModelConfiguration(
                "RiQiStore",
                schema: schema,
                url: resolvedURL,
                cloudKitDatabase: .private(cloudKitContainerIdentifier)
            )
            if let container = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
                return container
            }
        }

        let localConfig = ModelConfiguration(
            "RiQiStore",
            schema: schema,
            url: resolvedURL,
            cloudKitDatabase: .none
        )
        if let container = try? ModelContainer(for: schema, configurations: [localConfig]) {
            return container
        }

        let fallbackConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [fallbackConfig])
    }

    public static func preferredStoreURL() -> URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) {
            let dir = groupURL.appendingPathComponent("Database", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir.appendingPathComponent("RiQi.store")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("RiQi", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("RiQi.store")
    }
}
