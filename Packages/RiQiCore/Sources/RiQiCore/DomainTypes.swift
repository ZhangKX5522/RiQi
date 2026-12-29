import Foundation

/// 矿物十色标识符（与 RiQiDesign.Mineral 一一对应）。
nonisolated public enum MineralID: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case celadon, indigoMist, wisteria, roseClay, ochre
    case moss, cinnabar, glacier, sandalwood, graphite

    public var id: String { rawValue }

    public static let assignmentOrder: [MineralID] = [
        .celadon, .cinnabar, .indigoMist, .ochre, .wisteria,
        .moss, .glacier, .roseClay, .sandalwood, .graphite
    ]

    public static func suggested(forIndex index: Int) -> MineralID {
        assignmentOrder[abs(index) % assignmentOrder.count]
    }
}

/// 时段分组。
nonisolated public enum HabitPeriod: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case morning, allDay, evening

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .morning: "晨间"
        case .allDay: "全天"
        case .evening: "晚间"
        }
    }

    public var latin: String {
        switch self {
        case .morning: "Morning"
        case .allDay: "All day"
        case .evening: "Evening"
        }
    }
}

/// 习惯的四种科学形态。
nonisolated public enum HabitKind: Hashable, Codable, Sendable {
    /// 普通打卡（是 / 否）
    case check
    /// 量化目标（如 2,000 ml，步进 250）
    case quantity(target: Double, step: Double, unit: String)
    /// 子步骤清单
    case checklist(steps: [String])
    /// 戒除类（记录连续戒断天数与破戒复盘）
    case abstain(since: Date, previousBest: Int)

    public var isAbstain: Bool { if case .abstain = self { true } else { false } }
    public var isQuantity: Bool { if case .quantity = self { true } else { false } }
    public var isChecklist: Bool { if case .checklist = self { true } else { false } }
    public var isCheck: Bool { if case .check = self { true } else { false } }

    public var title: String {
        switch self {
        case .check: "普通"
        case .quantity: "量化"
        case .checklist: "清单"
        case .abstain: "戒除"
        }
    }

    public var kindCode: String {
        switch self {
        case .check: "check"
        case .quantity: "quantity"
        case .checklist: "checklist"
        case .abstain: "abstain"
        }
    }
}

/// 灵活执行周期规则。
nonisolated public enum HabitSchedule: Hashable, Codable, Sendable {
    /// 每天
    case daily
    /// 每周 N 次（1...6）
    case weeklyCount(Int)
    /// 每月 N 次（1...28）
    case monthlyCount(Int)
    /// 指定星期（ISO weekday: 1 = 周一 … 7 = 周日）
    case specificWeekdays([Int])
    /// 每隔 N 天（N >= 2，从 anchorDayKey 起算）
    case everyNDays(Int, anchorDayKey: String)

    public var descriptionText: String {
        switch self {
        case .daily:
            return "每天"
        case .weeklyCount(let n):
            return "每周 \(max(1, min(7, n))) 次"
        case .monthlyCount(let n):
            return "每月 \(max(1, min(31, n))) 次"
        case .specificWeekdays(let days):
            let sorted = Array(Set(days.filter { (1...7).contains($0) })).sorted()
            if sorted.isEmpty || sorted.count == 7 { return "每天" }
            if sorted == [1, 2, 3, 4, 5] { return "工作日" }
            if sorted == [1, 2, 3, 4, 5, 6] { return "周一至周六" }
            if sorted == [6, 7] { return "周末" }
            return "周" + sorted.map { DayCalendar.weekdayShort(isoWeekday: $0) }.joined(separator: "、")
        case .everyNDays(let interval, _):
            let n = max(2, interval)
            return n == 2 ? "隔天" : "每 \(n) 天"
        }
    }

    /// 某一天是否是该规则下的计划执行日。
    /// 对于 weeklyCount / monthlyCount，任何一天都可以记录，因此返回 true，由配额逻辑判断达标。
    public func isDue(on date: Date, calendar: Calendar = DayCalendar.calendar) -> Bool {
        switch self {
        case .daily, .weeklyCount, .monthlyCount:
            return true
        case .specificWeekdays(let days):
            let set = Set(days)
            guard !set.isEmpty else { return true }
            return set.contains(DayCalendar.isoWeekday(date, calendar: calendar))
        case .everyNDays(let interval, let anchorKey):
            let step = max(2, interval)
            guard let anchor = DayCalendar.date(fromDayKey: anchorKey, calendar: calendar) else { return true }
            let diff = calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor),
                                               to: calendar.startOfDay(for: date)).day ?? 0
            return ((diff % step) + step) % step == 0
        }
    }
}

/// 提醒配置。
nonisolated public struct ReminderConfig: Hashable, Codable, Sendable {
    public var enabled: Bool
    public var hour: Int
    public var minute: Int
    public var message: String

    public init(enabled: Bool = false, hour: Int = 9, minute: Int = 0, message: String = "") {
        self.enabled = enabled
        self.hour = max(0, min(23, hour))
        self.minute = max(0, min(59, minute))
        self.message = message
    }

    public var timeText: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

/// Apple Health 可选联动指标。
nonisolated public enum HealthMetricKind: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case none
    case steps
    case mindfulMinutes
    case workoutMinutes
    case activeEnergy
    case sleepHours
    case dietaryWaterML

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .none: "未联动"
        case .steps: "步数"
        case .mindfulMinutes: "正念分钟"
        case .workoutMinutes: "体能训练"
        case .activeEnergy: "活动能量"
        case .sleepHours: "睡眠时长"
        case .dietaryWaterML: "饮水量"
        }
    }

    public var defaultUnit: String {
        switch self {
        case .none: ""
        case .steps: "步"
        case .mindfulMinutes: "分钟"
        case .workoutMinutes: "分钟"
        case .activeEnergy: "千卡"
        case .sleepHours: "小时"
        case .dietaryWaterML: "ml"
        }
    }
}

/// 地点自动化配置（到达指定地点并停留一段时间后自动打卡）。
nonisolated public struct LocationTriggerConfig: Hashable, Codable, Sendable {
    public var enabled: Bool
    public var placeName: String
    public var latitude: Double
    public var longitude: Double
    public var radiusMeters: Double
    public var dwellMinutes: Int

    public init(
        enabled: Bool = false,
        placeName: String = "",
        latitude: Double = 0,
        longitude: Double = 0,
        radiusMeters: Double = 150,
        dwellMinutes: Int = 15
    ) {
        self.enabled = enabled
        self.placeName = placeName
        self.latitude = latitude
        self.longitude = longitude
        self.radiusMeters = max(50, min(1000, radiusMeters))
        self.dwellMinutes = max(1, min(180, dwellMinutes))
    }

    public var isConfigured: Bool {
        enabled && !placeName.isEmpty && (latitude != 0 || longitude != 0)
    }
}

/// 专注模式。
nonisolated public enum FocusModeKind: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case countdown, stopwatch, pomodoro

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .countdown: "倒计时"
        case .stopwatch: "正计时"
        case .pomodoro: "番茄"
        }
    }

    public var defaultDurationSeconds: Int {
        switch self {
        case .countdown: 10 * 60
        case .stopwatch: 60 * 60
        case .pomodoro: 25 * 60
        }
    }
}

/// 专注白噪音类型（纯本地 DSP 合成，无需大型音频包）。
nonisolated public enum AmbientSoundKind: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case silent, rain, warmNoise, stream

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .silent: "静默"
        case .rain: "细雨"
        case .warmNoise: "暖噪"
        case .stream: "溪水"
        }
    }

    public var symbol: String {
        switch self {
        case .silent: "speaker.slash"
        case .rain: "cloud.rain"
        case .warmNoise: "waveform"
        case .stream: "water.waves"
        }
    }
}

/// 习惯的不可变 UI 快照。
nonisolated public struct HabitSnapshotCore: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var symbol: String
    public var mineralID: MineralID
    public var kind: HabitKind
    public var period: HabitPeriod
    public var schedule: HabitSchedule
    /// 副标题展示的周期文字（若用户有自定义时长标注如 "10 分钟"，可合并展示）
    public var noteLabel: String
    public var sortOrder: Int
    public var streak: Int
    public var bestStreak: Int
    public var isResting: Bool
    public var isArchived: Bool
    public var createdAt: Date
    public var reminder: ReminderConfig
    public var healthMetric: HealthMetricKind
    public var locationTrigger: LocationTriggerConfig?

    public init(
        id: UUID = UUID(),
        name: String,
        symbol: String,
        mineralID: MineralID,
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
        self.mineralID = mineralID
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

    public var cadence: String {
        if !noteLabel.isEmpty { return noteLabel }
        if kind.isAbstain { return "戒除" }
        return schedule.descriptionText
    }
}

/// 破戒复盘快照。
nonisolated public struct RelapseSnapshot: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var occurredAt: Date
    public var previousDays: Int
    public var reflection: String

    public init(id: UUID = UUID(), occurredAt: Date, previousDays: Int, reflection: String) {
        self.id = id
        self.occurredAt = occurredAt
        self.previousDays = previousDays
        self.reflection = reflection
    }
}

/// 假期 / 休息记录快照。
nonisolated public struct VacationSnapshot: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var startDayKey: String
    public var endDayKey: String?
    public var reason: String

    public init(id: UUID = UUID(), startDayKey: String, endDayKey: String? = nil, reason: String = "") {
        self.id = id
        self.startDayKey = startDayKey
        self.endDayKey = endDayKey
        self.reason = reason
    }

    public func contains(dayKey: String) -> Bool {
        if dayKey < startDayKey { return false }
        if let end = endDayKey, dayKey > end { return false }
        return true
    }
}

/// 专注记录快照。
nonisolated public struct FocusSessionSnapshot: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var habitID: UUID?
    public var dayKey: String
    public var startedAt: Date
    public var durationSeconds: Int
    public var mode: FocusModeKind

    public init(
        id: UUID = UUID(),
        habitID: UUID?,
        dayKey: String,
        startedAt: Date,
        durationSeconds: Int,
        mode: FocusModeKind
    ) {
        self.id = id
        self.habitID = habitID
        self.dayKey = dayKey
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.mode = mode
    }
}

/// 日记与照片快照。
nonisolated public struct DayNoteSnapshot: Hashable, Sendable {
    public var dayKey: String
    public var text: String
    public var photoData: Data?
    public var isGlobalRest: Bool

    public init(dayKey: String, text: String = "", photoData: Data? = nil, isGlobalRest: Bool = false) {
        self.dayKey = dayKey
        self.text = text
        self.photoData = photoData
        self.isGlobalRest = isGlobalRest
    }

    public var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || photoData != nil
    }
}

/// 单日打卡条目快照。
nonisolated public struct EntryValueSnapshot: Hashable, Codable, Sendable {
    public var dayKey: String
    public var value: Double
    public var completedStepsMask: Int
    public var isRepaired: Bool
    public var completedAt: Date?

    public init(
        dayKey: String,
        value: Double,
        completedStepsMask: Int = 0,
        isRepaired: Bool = false,
        completedAt: Date? = nil
    ) {
        self.dayKey = dayKey
        self.value = value
        self.completedStepsMask = completedStepsMask
        self.isRepaired = isRepaired
        self.completedAt = completedAt
    }
}

// MARK: - Analytics Types

nonisolated public struct StrengthPoint: Identifiable, Hashable, Sendable {
    public let id: Int
    public let dayOffset: Int
    public let date: Date
    public let value: Double

    public init(id: Int, dayOffset: Int, date: Date, value: Double) {
        self.id = id
        self.dayOffset = dayOffset
        self.date = date
        self.value = value
    }
}

nonisolated public struct StreakRun: Identifiable, Hashable, Sendable {
    public var id: Int { start }
    public let start: Int
    public let end: Int
    public var length: Int { end - start + 1 }

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }
}

nonisolated public struct MonthlyRatePoint: Identifiable, Hashable, Sendable {
    public let id: String
    public let year: Int
    public let month: Int
    public let label: String
    public let rate: Double // 0...100
    public let completedDays: Int
    public let dueDays: Int

    public init(id: String, year: Int, month: Int, label: String, rate: Double, completedDays: Int, dueDays: Int) {
        self.id = id
        self.year = year
        self.month = month
        self.label = label
        self.rate = rate
        self.completedDays = completedDays
        self.dueDays = dueDays
    }
}

nonisolated public struct TimeOfDayPoint: Identifiable, Hashable, Sendable {
    public let id: Int
    /// 小时小数（0.0..<24.0）
    public let hour: Double
    /// 星期几（1...7，1 = 周一）
    public let weekday: Int
    public let dayKey: String

    public init(id: Int, hour: Double, weekday: Int, dayKey: String) {
        self.id = id
        self.hour = hour
        self.weekday = weekday
        self.dayKey = dayKey
    }
}

nonisolated public struct WallMonth: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let year: Int
    public let month: Int
    public let leadingBlanks: Int
    public let days: [Int]

    public init(id: String, title: String, year: Int, month: Int, leadingBlanks: Int, days: [Int]) {
        self.id = id
        self.title = title
        self.year = year
        self.month = month
        self.leadingBlanks = leadingBlanks
        self.days = days
    }
}
