import Foundation
import RiQiCore

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
#endif

/// 灵动岛与锁屏 Live Activity 生命周期控制器。
/// 仅存储 Sendable 的 activityID，在非隔离异步上下文中安全操作 ActivityKit，满足 Swift 6 严格并发。
final class LiveActivityController {
    static let shared = LiveActivityController()

    private var currentActivityID: String?

    private init() {}

    func start(
        habit: HabitSnapshot?,
        mode: FocusModeKind,
        targetSeconds: Int,
        elapsedSeconds: Int
    ) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = FocusActivityAttributes(
            habitID: habit?.id.uuidString ?? "",
            habitName: habit?.name ?? "专注",
            symbol: habit?.symbol ?? "timer",
            mineralID: habit?.mineral.coreID ?? .graphite,
            isStopwatch: mode == .stopwatch
        )
        let now = Date.now
        let remaining = max(1, targetSeconds - elapsedSeconds)
        let state = FocusActivityAttributes.ContentState(
            startedAt: now.addingTimeInterval(-TimeInterval(elapsedSeconds)),
            endDate: mode == .stopwatch ? nil : now.addingTimeInterval(TimeInterval(remaining)),
            elapsedSeconds: elapsedSeconds,
            targetSeconds: targetSeconds,
            isPaused: false,
            modeTitle: mode.title
        )
        let staleDate = now.addingTimeInterval(TimeInterval(remaining + 60))
        Task {
            await Self.endAllActivities()
            let newID = Self.requestActivity(attributes: attributes, state: state, staleDate: staleDate)
            await MainActor.run {
                self.currentActivityID = newID
            }
        }
        #endif
    }

    func update(
        mode: FocusModeKind,
        targetSeconds: Int,
        elapsedSeconds: Int,
        isPaused: Bool
    ) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard let id = currentActivityID else { return }
        let now = Date.now
        let remaining = max(0, targetSeconds - elapsedSeconds)
        let state = FocusActivityAttributes.ContentState(
            startedAt: now.addingTimeInterval(-TimeInterval(elapsedSeconds)),
            endDate: (mode == .stopwatch || isPaused) ? nil : now.addingTimeInterval(TimeInterval(remaining)),
            elapsedSeconds: elapsedSeconds,
            targetSeconds: targetSeconds,
            isPaused: isPaused,
            modeTitle: mode.title
        )
        let staleDate = now.addingTimeInterval(TimeInterval(remaining + 60))
        Task {
            await Self.updateActivity(id: id, state: state, staleDate: staleDate)
        }
        #endif
    }

    func end(finalElapsed: Int, targetSeconds: Int, modeTitle: String) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard let id = currentActivityID else { return }
        currentActivityID = nil
        let state = FocusActivityAttributes.ContentState(
            startedAt: .now.addingTimeInterval(-TimeInterval(finalElapsed)),
            endDate: nil,
            elapsedSeconds: finalElapsed,
            targetSeconds: targetSeconds,
            isPaused: true,
            modeTitle: modeTitle
        )
        Task {
            await Self.endActivity(id: id, state: state)
        }
        #endif
    }

    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    private nonisolated static func requestActivity(
        attributes: FocusActivityAttributes,
        state: FocusActivityAttributes.ContentState,
        staleDate: Date
    ) -> String? {
        let content = ActivityContent(state: state, staleDate: staleDate)
        return try? Activity.request(attributes: attributes, content: content, pushType: nil).id
    }

    private nonisolated static func updateActivity(
        id: String,
        state: FocusActivityAttributes.ContentState,
        staleDate: Date
    ) async {
        let content = ActivityContent(state: state, staleDate: staleDate)
        for activity in Activity<FocusActivityAttributes>.activities where activity.id == id {
            await activity.update(content)
        }
    }

    private nonisolated static func endActivity(
        id: String,
        state: FocusActivityAttributes.ContentState
    ) async {
        let content = ActivityContent(state: state, staleDate: nil)
        for activity in Activity<FocusActivityAttributes>.activities where activity.id == id {
            await activity.end(content, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func endAllActivities() async {
        for activity in Activity<FocusActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
    #endif
}
