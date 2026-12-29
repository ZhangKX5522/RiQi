import Foundation
import RiQiCore

#if canImport(HealthKit) && !targetEnvironment(macCatalyst)
import HealthKit
#endif

/// Apple Health 可选只读联动服务。
/// 读取今日步数、正念分钟、训练时长、活动能量、睡眠时长与饮水量，自动推进对应习惯。
final class HealthSyncManager {
    static let shared = HealthSyncManager()

    #if canImport(HealthKit) && !targetEnvironment(macCatalyst)
    private let healthStore = HKHealthStore()
    #endif

    private init() {}

    var isAvailable: Bool {
        #if canImport(HealthKit) && !targetEnvironment(macCatalyst)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    @discardableResult
    func syncAll(store: HabitStore) async -> Int {
        let linked = store.habits.filter { $0.healthMetric != .none && !$0.isResting }
        guard !linked.isEmpty else { return 0 }

        #if canImport(HealthKit) && !targetEnvironment(macCatalyst)
        guard HKHealthStore.isHealthDataAvailable() else { return 0 }
        let types = Set(linked.compactMap { hkObjectType(for: $0.healthMetric) })
        guard !types.isEmpty else { return 0 }

        do {
            try await healthStore.requestAuthorization(toShare: [], read: types)
        } catch {
            return 0
        }

        var updatedCount = 0
        for habit in linked {
            guard let measured = await fetchTodayValue(for: habit.healthMetric), measured > 0 else { continue }
            let current = store.raw(habit, day: 0)
            switch habit.kind {
            case .check:
                if current < 1 {
                    store.act(habit, day: 0)
                    updatedCount += 1
                }
            case .quantity(_, _, _):
                if measured > current {
                    store.setQuantity(habit, value: measured.rounded(), day: 0)
                    updatedCount += 1
                }
            case .checklist, .abstain:
                break
            }
        }
        return updatedCount
        #else
        return 0
        #endif
    }

    #if canImport(HealthKit) && !targetEnvironment(macCatalyst)
    private func hkObjectType(for metric: HealthMetricKind) -> HKObjectType? {
        switch metric {
        case .none: return nil
        case .steps: return HKObjectType.quantityType(forIdentifier: .stepCount)
        case .mindfulMinutes: return HKObjectType.categoryType(forIdentifier: .mindfulSession)
        case .workoutMinutes: return HKObjectType.workoutType()
        case .activeEnergy: return HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)
        case .sleepHours: return HKObjectType.categoryType(forIdentifier: .sleepAnalysis)
        case .dietaryWaterML: return HKObjectType.quantityType(forIdentifier: .dietaryWater)
        }
    }

    private func fetchTodayValue(for metric: HealthMetricKind) async -> Double? {
        let start = DayCalendar.startOfDay(.now)
        let now = Date.now
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)

        switch metric {
        case .none:
            return nil
        case .steps:
            return await cumulativeSum(.stepCount, unit: .count(), predicate: predicate)
        case .activeEnergy:
            return await cumulativeSum(.activeEnergyBurned, unit: .kilocalorie(), predicate: predicate)
        case .dietaryWaterML:
            return await cumulativeSum(.dietaryWater, unit: .literUnit(with: .milli), predicate: predicate)
        case .mindfulMinutes:
            guard let catType = HKObjectType.categoryType(forIdentifier: .mindfulSession) else { return nil }
            return await totalDurationMinutes(for: catType, predicate: predicate)
        case .sleepHours:
            guard let catType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
            let yesterdayEvening = DayCalendar.calendar.date(byAdding: .hour, value: -12, to: start) ?? start
            let sleepPred = HKQuery.predicateForSamples(withStart: yesterdayEvening, end: now, options: [])
            guard let mins = await totalDurationMinutes(for: catType, predicate: sleepPred) else { return nil }
            return (mins / 60.0 * 10).rounded() / 10.0
        case .workoutMinutes:
            return await totalDurationMinutes(for: HKObjectType.workoutType(), predicate: predicate)
        }
    }

    private func cumulativeSum(
        _ id: HKQuantityTypeIdentifier,
        unit: HKUnit,
        predicate: NSPredicate
    ) async -> Double? {
        guard let qType = HKObjectType.quantityType(forIdentifier: id) else { return nil }
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: qType, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, stats, _ in
                let value = stats?.sumQuantity()?.doubleValue(for: unit)
                continuation.resume(returning: value)
            }
            healthStore.execute(query)
        }
    }

    private func totalDurationMinutes(for sampleType: HKSampleType, predicate: NSPredicate) async -> Double? {
        await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: sampleType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                guard let samples, !samples.isEmpty else {
                    continuation.resume(returning: nil)
                    return
                }
                let seconds = samples.reduce(0.0) { $0 + $1.endDate.timeIntervalSince($1.startDate) }
                continuation.resume(returning: seconds / 60.0)
            }
            healthStore.execute(query)
        }
    }
    #endif
}
