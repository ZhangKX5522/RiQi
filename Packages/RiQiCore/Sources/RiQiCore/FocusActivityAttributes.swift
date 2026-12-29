#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
import Foundation

/// 专注计时灵动岛 & 锁屏 Live Activity 属性（App 与 RiQiWidgets 共享）。
nonisolated public struct FocusActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var startedAt: Date
        public var endDate: Date?
        public var elapsedSeconds: Int
        public var targetSeconds: Int
        public var isPaused: Bool
        public var modeTitle: String

        public init(
            startedAt: Date,
            endDate: Date?,
            elapsedSeconds: Int,
            targetSeconds: Int,
            isPaused: Bool,
            modeTitle: String
        ) {
            self.startedAt = startedAt
            self.endDate = endDate
            self.elapsedSeconds = elapsedSeconds
            self.targetSeconds = targetSeconds
            self.isPaused = isPaused
            self.modeTitle = modeTitle
        }

        public var progress: Double {
            guard targetSeconds > 0 else { return 0 }
            return max(0, min(1, Double(elapsedSeconds) / Double(targetSeconds)))
        }
    }

    public var habitID: String
    public var habitName: String
    public var symbol: String
    public var mineralID: MineralID
    public var isStopwatch: Bool

    public init(
        habitID: String,
        habitName: String,
        symbol: String,
        mineralID: MineralID,
        isStopwatch: Bool
    ) {
        self.habitID = habitID
        self.habitName = habitName
        self.symbol = symbol
        self.mineralID = mineralID
        self.isStopwatch = isStopwatch
    }
}
#endif
