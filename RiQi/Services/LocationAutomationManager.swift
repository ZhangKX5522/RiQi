import CoreLocation
import Foundation
import RiQiCore

/// 地点自动化管理器（到达指定地点并停留一段时间后自动打卡）。
final class LocationAutomationManager: NSObject, @unchecked Sendable {
    static let shared = LocationAutomationManager()

    private let manager = CLLocationManager()
    private var locationCaptureCallback: ((CLLocationCoordinate2D?) -> Void)?
    private var activeHabitsByID: [UUID: HabitSnapshot] = [:]
    private var dwellTasks: [UUID: Task<Void, Never>] = [:]
    weak var activeStore: HabitStore?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func configure(store: HabitStore) {
        activeStore = store
        syncRegions(for: store.habits)
    }

    func requestAuthorizationAndSync(habits: [HabitSnapshot]) {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        manager.requestAlwaysAuthorization()
        #else
        manager.requestWhenInUseAuthorization()
        #endif
        syncRegions(for: habits)
    }

    func captureCurrentCoordinate(completion: @escaping (CLLocationCoordinate2D?) -> Void) {
        locationCaptureCallback = completion
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        if let cached = manager.location {
            locationCaptureCallback = nil
            completion(cached.coordinate)
            return
        }
        manager.requestLocation()
    }

    func syncRegions(for habits: [HabitSnapshot]) {
        activeHabitsByID = Dictionary(uniqueKeysWithValues: habits.map { ($0.id, $0) })

        #if os(iOS) && !targetEnvironment(macCatalyst)
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }

        // 清理不再需要的地理围栏
        for existing in manager.monitoredRegions where existing.identifier.hasPrefix("riqi.loc.") {
            manager.stopMonitoring(for: existing)
        }

        // iOS 单 App 最多监听 20 个地理围栏
        let configured = habits
            .filter { !$0.isArchived && !$0.isResting && ($0.locationTrigger?.isConfigured == true) }
            .prefix(18)

        for habit in configured {
            guard let loc = habit.locationTrigger else { continue }
            let center = CLLocationCoordinate2D(latitude: loc.latitude, longitude: loc.longitude)
            let region = CLCircularRegion(
                center: center,
                radius: min(loc.radiusMeters, manager.maximumRegionMonitoringDistance),
                identifier: "riqi.loc.\(habit.id.uuidString)"
            )
            region.notifyOnEntry = true
            region.notifyOnExit = true
            manager.startMonitoring(for: region)
        }
        #endif
    }

    private func handleRegionEnter(habitID: UUID) {
        guard let habit = activeHabitsByID[habitID],
              let config = habit.locationTrigger,
              config.isConfigured else { return }

        dwellTasks[habitID]?.cancel()
        let dwellSeconds = UInt64(max(1, config.dwellMinutes)) * 60
        let placeName = config.placeName
        let dwellMinutes = config.dwellMinutes
        let habitName = habit.name

        dwellTasks[habitID] = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: dwellSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            guard let store = self?.activeStore,
                  let live = store.habit(id: habitID),
                  store.fraction(live, day: 0) < 1 else { return }

            if case .quantity(let target, _, _) = live.kind {
                store.setQuantity(live, value: target, day: 0)
            } else {
                store.act(live, day: 0)
            }
            NotificationManager.shared.postQuietLocationNotification(
                habitName: habitName,
                placeName: placeName,
                dwellMinutes: dwellMinutes
            )
        }
    }

    private func handleRegionExit(habitID: UUID) {
        dwellTasks[habitID]?.cancel()
        dwellTasks[habitID] = nil
    }
}

extension LocationAutomationManager: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let coord = locations.last?.coordinate
        Task { @MainActor in
            let cb = LocationAutomationManager.shared.locationCaptureCallback
            LocationAutomationManager.shared.locationCaptureCallback = nil
            cb?(coord)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            let cb = LocationAutomationManager.shared.locationCaptureCallback
            LocationAutomationManager.shared.locationCaptureCallback = nil
            cb?(nil)
        }
    }

    #if os(iOS) && !targetEnvironment(macCatalyst)
    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let prefix = "riqi.loc."
        guard region.identifier.hasPrefix(prefix),
              let id = UUID(uuidString: String(region.identifier.dropFirst(prefix.count))) else { return }
        Task { @MainActor in
            LocationAutomationManager.shared.handleRegionEnter(habitID: id)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let prefix = "riqi.loc."
        guard region.identifier.hasPrefix(prefix),
              let id = UUID(uuidString: String(region.identifier.dropFirst(prefix.count))) else { return }
        Task { @MainActor in
            LocationAutomationManager.shared.handleRegionExit(habitID: id)
        }
    }
    #endif
}
