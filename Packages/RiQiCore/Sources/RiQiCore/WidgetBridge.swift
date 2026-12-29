import Foundation

/// App、WidgetKit 与 App Intents 之间的轻量共享载荷（存放在 App Group 中）。
///
/// 主 App 每次写入数据都会同步刷新此快照；Widget 交互打卡也通过此载荷与 SwiftData 共享容器双向同步。
nonisolated public struct WidgetSnapshotPayload: Codable, Sendable {
    public struct BrickLayerDTO: Codable, Hashable, Sendable {
        public var mineralID: MineralID
        public var amount: Double

        public init(mineralID: MineralID, amount: Double) {
            self.mineralID = mineralID
            self.amount = amount
        }
    }

    public struct HabitItemDTO: Codable, Hashable, Identifiable, Sendable {
        public var id: UUID
        public var name: String
        public var symbol: String
        public var mineralID: MineralID
        public var kindCode: String
        public var currentValue: Double
        public var targetValue: Double
        public var stepValue: Double
        public var unit: String
        public var fraction: Double
        public var streak: Int
        public var bestStreak: Int
        public var isResting: Bool
        /// 近 16 周（112 天）完成度数组，用于单习惯热力图小组件
        public var recent112Days: [Double]
        /// 近 16 周补卡标记
        public var recent112Repaired: [Bool]
        /// 近 16 周休息标记
        public var recent112Resting: [Bool]

        public init(
            id: UUID,
            name: String,
            symbol: String,
            mineralID: MineralID,
            kindCode: String,
            currentValue: Double,
            targetValue: Double,
            stepValue: Double,
            unit: String,
            fraction: Double,
            streak: Int,
            bestStreak: Int,
            isResting: Bool,
            recent112Days: [Double] = [],
            recent112Repaired: [Bool] = [],
            recent112Resting: [Bool] = []
        ) {
            self.id = id
            self.name = name
            self.symbol = symbol
            self.mineralID = mineralID
            self.kindCode = kindCode
            self.currentValue = currentValue
            self.targetValue = targetValue
            self.stepValue = stepValue
            self.unit = unit
            self.fraction = fraction
            self.streak = streak
            self.bestStreak = bestStreak
            self.isResting = isResting
            self.recent112Days = recent112Days
            self.recent112Repaired = recent112Repaired
            self.recent112Resting = recent112Resting
        }
    }

    public struct WeekDayDTO: Codable, Hashable, Sendable {
        public var dayKey: String
        public var weekdayShort: String
        public var isToday: Bool
        public var isFuture: Bool
        public var isPerfect: Bool
        public var isRepaired: Bool
        public var isResting: Bool
        public var layers: [BrickLayerDTO]

        public init(
            dayKey: String,
            weekdayShort: String,
            isToday: Bool,
            isFuture: Bool,
            isPerfect: Bool,
            isRepaired: Bool,
            isResting: Bool,
            layers: [BrickLayerDTO]
        ) {
            self.dayKey = dayKey
            self.weekdayShort = weekdayShort
            self.isToday = isToday
            self.isFuture = isFuture
            self.isPerfect = isPerfect
            self.isRepaired = isRepaired
            self.isResting = isResting
            self.layers = layers
        }
    }

    public var updatedAt: Date
    public var todayKey: String
    public var todayLayers: [BrickLayerDTO]
    public var week: [WeekDayDTO]
    public var habits: [HabitItemDTO]

    public var doneCount: Int { todayLayers.filter { $0.amount >= 1 }.count }
    public var totalCount: Int { todayLayers.count }
    public var isPerfectToday: Bool { totalCount > 0 && doneCount == totalCount }

    public init(
        updatedAt: Date = .now,
        todayKey: String = DayCalendar.dayKey(offset: 0),
        todayLayers: [BrickLayerDTO],
        week: [WeekDayDTO],
        habits: [HabitItemDTO]
    ) {
        self.updatedAt = updatedAt
        self.todayKey = todayKey
        self.todayLayers = todayLayers
        self.week = week
        self.habits = habits
    }

    /// 供未配置数据时用于 Widget Gallery 预览的示例载荷。
    public static var sample: WidgetSnapshotPayload {
        let minerals: [MineralID] = [.celadon, .ochre, .glacier, .indigoMist, .wisteria]
        func day(_ amounts: [Double]) -> [BrickLayerDTO] {
            zip(minerals, amounts).map { BrickLayerDTO(mineralID: $0, amount: $1) }
        }
        let weekOffsets = DayCalendar.weekOffsets(containing: 0)
        let todayIdx = DayCalendar.mondayIndex(.now)
        let sampleAmounts: [[Double]] = [
            [1, 1, 1, 1, 1],
            [1, 1, 0.8, 1, 0],
            [1, 0, 1, 1, 1],
            [1, 0.5, 0.62, 0, 0],
            [], [], []
        ]
        let week: [WeekDayDTO] = weekOffsets.enumerated().map { idx, offset in
            let date = DayCalendar.date(offset: offset)
            let amounts = idx < sampleAmounts.count ? sampleAmounts[idx] : []
            let layers = offset > 0 ? [] : day(amounts.isEmpty ? [1, 0.5, 0.62, 0, 0] : amounts)
            return WeekDayDTO(
                dayKey: DayCalendar.dayKey(for: date),
                weekdayShort: DayCalendar.weekdayShort(date),
                isToday: idx == todayIdx,
                isFuture: offset > 0,
                isPerfect: !layers.isEmpty && layers.allSatisfy { $0.amount >= 1 },
                isRepaired: idx == 1 && offset < 0,
                isResting: false,
                layers: layers
            )
        }
        var rng = CoreSeededRandom(seed: 42)
        let heat112 = (0..<112).map { i -> Double in
            let r = rng.unit()
            return r < 0.72 ? 1.0 : (r < 0.84 ? 0.5 : 0.0)
        }
        let habits: [HabitItemDTO] = [
            HabitItemDTO(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                         name: "冥想", symbol: "wind", mineralID: .celadon, kindCode: "check",
                         currentValue: 1, targetValue: 1, stepValue: 1, unit: "", fraction: 1,
                         streak: 12, bestStreak: 34, isResting: false, recent112Days: heat112),
            HabitItemDTO(id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                         name: "晨间伸展", symbol: "figure.flexibility", mineralID: .ochre, kindCode: "checklist",
                         currentValue: 2, targetValue: 4, stepValue: 1, unit: "步", fraction: 0.5,
                         streak: 4, bestStreak: 21, isResting: false, recent112Days: heat112),
            HabitItemDTO(id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                         name: "喝水", symbol: "drop", mineralID: .glacier, kindCode: "quantity",
                         currentValue: 1250, targetValue: 2000, stepValue: 250, unit: "ml", fraction: 0.625,
                         streak: 31, bestStreak: 31, isResting: false, recent112Days: heat112),
            HabitItemDTO(id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
                         name: "阅读", symbol: "book.closed", mineralID: .indigoMist, kindCode: "quantity",
                         currentValue: 0, targetValue: 30, stepValue: 5, unit: "页", fraction: 0,
                         streak: 7, bestStreak: 58, isResting: false, recent112Days: heat112),
            HabitItemDTO(id: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!,
                         name: "写日记", symbol: "pencil.line", mineralID: .wisteria, kindCode: "check",
                         currentValue: 0, targetValue: 1, stepValue: 1, unit: "", fraction: 0,
                         streak: 19, bestStreak: 19, isResting: false, recent112Days: heat112)
        ]
        return WidgetSnapshotPayload(
            todayLayers: day([1, 0.5, 0.625, 0, 0]),
            week: week,
            habits: habits
        )
    }
}

/// 跨进程共享读写通道（App Group 优先，降级到 Application Support）。
nonisolated public enum WidgetBridge {
    private static let fileName = "widget_snapshot.json"
    private static let pendingActionsKey = "riqi.widget.pendingActions"

    public struct PendingWidgetAction: Codable, Sendable {
        public var habitID: UUID
        public var dayKey: String
        public var delta: Double? // nil 表示 toggle/步进默认 act
        public var timestamp: Date

        public init(habitID: UUID, dayKey: String, delta: Double? = nil, timestamp: Date = .now) {
            self.habitID = habitID
            self.dayKey = dayKey
            self.delta = delta
            self.timestamp = timestamp
        }
    }

    private static func storageURL() -> URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: RiQiModelContainer.appGroupIdentifier) {
            return groupURL.appendingPathComponent(fileName)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = support.appendingPathComponent("RiQi", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }

    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: RiQiModelContainer.appGroupIdentifier) ?? .standard
    }

    public static func save(_ payload: WidgetSnapshotPayload) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL(), options: .atomic)
    }

    public static func load() -> WidgetSnapshotPayload? {
        guard let data = try? Data(contentsOf: storageURL()) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshotPayload.self, from: data)
    }

    public static func enqueueAction(_ action: PendingWidgetAction) {
        var queue = loadPendingActions()
        queue.append(action)
        if let data = try? JSONEncoder().encode(queue) {
            sharedDefaults.set(data, forKey: pendingActionsKey)
        }
    }

    public static func loadPendingActions() -> [PendingWidgetAction] {
        guard let data = sharedDefaults.data(forKey: pendingActionsKey),
              let items = try? JSONDecoder().decode([PendingWidgetAction].self, from: data) else {
            return []
        }
        return items
    }

    public static func clearPendingActions() {
        sharedDefaults.removeObject(forKey: pendingActionsKey)
    }
}
