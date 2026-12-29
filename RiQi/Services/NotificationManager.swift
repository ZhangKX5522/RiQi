import Foundation
import UserNotifications
import RiQiCore

/// 可交互通知管理器（设计指南 §9.3 & §11）：
/// - 温和默认文案，无 emoji，无感叹号
/// - 通知栏直接支持「完成」「15 分钟后」「记录一次」
final class NotificationManager: NSObject, @unchecked Sendable {
    static let shared = NotificationManager()

    private nonisolated static let checkCategoryID = "RIQI_CHECK_HABIT"
    private nonisolated static let quantityCategoryID = "RIQI_QUANTITY_HABIT"
    private nonisolated static let actionComplete = "RIQI_COMPLETE"
    private nonisolated static let actionIncrement = "RIQI_INCREMENT"
    private nonisolated static let actionSnooze15 = "RIQI_SNOOZE_15"

    private(set) var authorizationLabel = "未开启"
    weak var activeStore: HabitStore?

    private override init() {
        super.init()
    }

    func configure(store: HabitStore) {
        activeStore = store
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        registerCategories(center)
        refreshAuthorizationStatus()
    }

    private func registerCategories(_ center: UNUserNotificationCenter) {
        let complete = UNNotificationAction(identifier: Self.actionComplete, title: "完成", options: [])
        let increment = UNNotificationAction(identifier: Self.actionIncrement, title: "记录一次", options: [])
        let snooze = UNNotificationAction(identifier: Self.actionSnooze15, title: "15 分钟后", options: [])

        let checkCat = UNNotificationCategory(
            identifier: Self.checkCategoryID,
            actions: [complete, snooze],
            intentIdentifiers: [],
            options: []
        )
        let quantityCat = UNNotificationCategory(
            identifier: Self.quantityCategoryID,
            actions: [increment, complete, snooze],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([checkCat, quantityCat])
    }

    func refreshAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let label: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral: label = "已开启"
            case .denied: label = "已关闭"
            case .notDetermined: label = "未开启"
            @unknown default: label = "未开启"
            }
            Task { @MainActor in
                self?.authorizationLabel = label
            }
        }
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        authorizationLabel = granted ? "已开启" : "已关闭"
        return granted
    }

    func syncAllReminders(for habits: [HabitSnapshot]) {
        for h in habits {
            syncReminder(for: h)
        }
    }

    func syncReminder(for habit: HabitSnapshot) {
        let center = UNUserNotificationCenter.current()
        let identifier = "riqi.habit.\(habit.id.uuidString)"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        guard habit.reminder.enabled && !habit.isArchived && !habit.isResting else { return }

        let content = UNMutableNotificationContent()
        content.title = habit.name
        let custom = habit.reminder.message.trimmingCharacters(in: .whitespacesAndNewlines)
        content.body = custom.isEmpty
            ? HabitEngine.gentleDefaultReminder(name: habit.name, symbol: habit.symbol, kind: habit.kind)
            : custom
        content.sound = .default
        content.categoryIdentifier = habit.kind.isQuantity ? Self.quantityCategoryID : Self.checkCategoryID
        content.userInfo = [
            "habitID": habit.id.uuidString,
            "habitName": habit.name
        ]

        var dateComponents = DateComponents()
        dateComponents.hour = habit.reminder.hour
        dateComponents.minute = habit.reminder.minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request)
    }

    func removeReminder(forHabitID id: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["riqi.habit.\(id.uuidString)"])
    }

    func postQuietLocationNotification(habitName: String, placeName: String, dwellMinutes: Int) {
        let content = UNMutableNotificationContent()
        content.title = habitName
        content.body = "到达\(placeName)已满 \(dwellMinutes) 分钟，已为你记下。"
        content.sound = .default
        let req = UNNotificationRequest(
            identifier: "riqi.loc.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req)
    }
}

extension NotificationManager: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        guard let idString = info["habitID"] as? String,
              let habitID = UUID(uuidString: idString) else { return }

        switch response.actionIdentifier {
        case Self.actionSnooze15:
            let snoozeContent = response.notification.request.content.mutableCopy() as? UNMutableNotificationContent
                ?? UNMutableNotificationContent()
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 15 * 60, repeats: false)
            let req = UNNotificationRequest(identifier: "riqi.snooze.\(habitID.uuidString)", content: snoozeContent, trigger: trigger)
            try? await center.add(req)

        case Self.actionComplete, Self.actionIncrement:
            let todayKey = DayCalendar.dayKey(offset: 0)
            let isCompleteAction = response.actionIdentifier == Self.actionComplete
            await MainActor.run {
                if let store = NotificationManager.shared.activeStore,
                   let habit = store.habit(id: habitID) {
                    if isCompleteAction, case .quantity(let target, _, _) = habit.kind {
                        _ = store.setQuantity(habit, value: max(store.raw(habit, day: 0), target), day: 0)
                    } else {
                        _ = store.act(habit, day: 0)
                    }
                } else {
                    WidgetBridge.enqueueAction(WidgetBridge.PendingWidgetAction(
                        habitID: habitID,
                        dayKey: todayKey,
                        delta: nil
                    ))
                }
            }

        default:
            break
        }
    }
}
