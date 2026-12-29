import Foundation
import Observation
import SwiftData
import WidgetKit
import RiQiCore
import RiQiDesign

/// 真实数据仓库（SwiftData + CloudKit 私有同步 + App Group 小组件桥接）。
///
/// 在内存中维护 O(1) 的日期/习惯索引缓存，保证「今日地层」与「一年之墙（365 砖）」
/// 保持 120Hz 零卡顿渲染；所有写入即时落盘 SwiftData 并同步刷新小组件与通知。
@Observable
final class HabitStore {
    // MARK: - Observable State

    /// 全部未归档习惯（按 period & sortOrder 排序）
    var habits: [HabitSnapshot] = []
    /// 已归档习惯（保留全部历史数据）
    var archivedHabits: [HabitSnapshot] = []
    /// 当前查看的日期偏移：0 = 今天，-1 = 昨天…
    var selectedDay: Int = 0
    /// 当前周历条所在周偏移（0 = 本周，-7 = 上周…）
    var weekAnchorOffset: Int = 0
    /// 刚刚达成完美日的标记（用于金点落定与 600ms 光泽扫过）
    var perfectShimmerToken: Int = 0
    /// 最近一次同步/错误提示（克制文案，绝无感叹号）
    var statusNotice: String?

    /// 预计算的单日墙砖渲染数据（O(1) 查表，切换至「墙」时零日历计算，锁定 120fps）。
    struct PrecomputedBrick: Equatable, Sendable {
        var dayOffset: Int
        var layers: [BrickLayer]
        var isToday: Bool
        var isPerfect: Bool
        var isRepaired: Bool
        var isResting: Bool
        var hasJournal: Bool
    }

    struct PrecomputedWall {
        var months: [WallMonth]
        var bricksByDay: [Int: PrecomputedBrick]
        var builtCount: Int
        var perfectCount: Int
    }

    /// 默认全量「近一年之墙」的预计算缓存，仅在 reload() 时构建一次。
    private(set) var defaultWallCache = PrecomputedWall(months: [], bricksByDay: [:], builtCount: 0, perfectCount: 0)

    // MARK: - Storage & Indexed Cache

    let container: ModelContainer
    private let context: ModelContext
    private var referenceDateOverride: Date?
    private let syncWidgets: Bool

    /// habitID -> (dayKey -> EntryValueSnapshot)
    private var entriesIndex: [UUID: [String: EntryValueSnapshot]] = [:]
    /// dayKey -> DayNoteSnapshot
    private var notesIndex: [String: DayNoteSnapshot] = [:]
    /// habitID -> [RelapseSnapshot]
    private var relapsesIndex: [UUID: [RelapseSnapshot]] = [:]
    /// habitID -> [VacationSnapshot]
    private var vacationsIndex: [UUID: [VacationSnapshot]] = [:]
    /// habitID -> [FocusSessionSnapshot]
    private var focusIndex: [UUID: [FocusSessionSnapshot]] = [:]
    /// 所有发生过补卡的 dayOffset（相对于今天）
    private var repairedDayKeys: Set<String> = []
    /// 所有全天休息的 dayKey
    private var globalRestDayKeys: Set<String> = []

    var referenceDate: Date { referenceDateOverride ?? .now }

    // MARK: - Init

    init(
        container: ModelContainer? = nil,
        inMemory: Bool = false,
        seedSample: Bool = false,
        referenceDate: Date? = nil,
        syncWidgets: Bool = true
    ) {
        self.referenceDateOverride = referenceDate
        self.syncWidgets = syncWidgets
        if let container {
            self.container = container
        } else {
            do {
                self.container = try RiQiModelContainer.make(inMemory: inMemory)
            } catch {
                // 极端情况下降级至内存容器，绝不崩溃
                self.container = try! RiQiModelContainer.make(inMemory: true)
            }
        }
        self.context = self.container.mainContext
        self.context.autosaveEnabled = true

        if seedSample {
            SampleDataSeeder.seed(into: context, referenceDate: self.referenceDate)
        }
        reload()
        drainPendingWidgetActions()
    }

    static func sampleStore(referenceDate: Date? = nil) -> HabitStore {
        HabitStore(inMemory: true, seedSample: true, referenceDate: referenceDate, syncWidgets: false)
    }

    static func emptyStore(referenceDate: Date? = nil) -> HabitStore {
        HabitStore(inMemory: true, seedSample: false, referenceDate: referenceDate, syncWidgets: false)
    }

    // MARK: - Reload & Index Rebuild

    func reload() {
        let records = (try? context.fetch(FetchDescriptor<HabitRecord>(
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]
        ))) ?? []
        let notes = (try? context.fetch(FetchDescriptor<DayNote>())) ?? []

        var newNotes: [String: DayNoteSnapshot] = [:]
        var newGlobalRest: Set<String> = []
        for n in notes {
            let snap = DayNoteSnapshot(dayKey: n.dayKey, text: n.text, photoData: n.photoData, isGlobalRest: n.isGlobalRest)
            newNotes[n.dayKey] = snap
            if n.isGlobalRest { newGlobalRest.insert(n.dayKey) }
        }
        notesIndex = newNotes
        globalRestDayKeys = newGlobalRest

        var newEntries: [UUID: [String: EntryValueSnapshot]] = [:]
        var newRelapses: [UUID: [RelapseSnapshot]] = [:]
        var newVacations: [UUID: [VacationSnapshot]] = [:]
        var newFocus: [UUID: [FocusSessionSnapshot]] = [:]
        var newRepaired: Set<String> = []

        var activeList: [HabitSnapshot] = []
        var archivedList: [HabitSnapshot] = []

        let ref = referenceDate

        for r in records {
            var eMap: [String: EntryValueSnapshot] = [:]
            for e in (r.entries ?? []) {
                let snap = EntryValueSnapshot(
                    dayKey: e.dayKey,
                    value: e.value,
                    completedStepsMask: e.completedStepsMask,
                    isRepaired: e.isRepaired,
                    completedAt: e.completedAt
                )
                eMap[e.dayKey] = snap
                if e.isRepaired && e.value > 0 { newRepaired.insert(e.dayKey) }
            }
            newEntries[r.id] = eMap

            let rels = (r.relapses ?? [])
                .map { RelapseSnapshot(id: $0.id, occurredAt: $0.occurredAt, previousDays: $0.previousDays, reflection: $0.reflection) }
                .sorted { $0.occurredAt > $1.occurredAt }
            newRelapses[r.id] = rels

            let vacs = (r.vacations ?? [])
                .map { VacationSnapshot(id: $0.id, startDayKey: $0.startDayKey, endDayKey: $0.endDayKey, reason: $0.reason) }
                .sorted { $0.startDayKey > $1.startDayKey }
            newVacations[r.id] = vacs

            let sessions = (r.focusSessions ?? [])
                .map { FocusSessionSnapshot(id: $0.id, habitID: r.id, dayKey: $0.dayKey, startedAt: $0.startedAt, durationSeconds: $0.durationSeconds, mode: $0.mode) }
                .sorted { $0.startedAt > $1.startedAt }
            newFocus[r.id] = sessions

            let streakInfo = HabitEngine.streaks(
                kind: r.kind,
                schedule: r.schedule,
                entriesByDayKey: eMap,
                vacations: vacs,
                globalRestDayKeys: newGlobalRest,
                habitCurrentlyResting: r.isResting,
                relapses: rels,
                referenceDate: ref
            )

            let snapshot = HabitSnapshot(
                id: r.id,
                name: r.name,
                symbol: r.symbol,
                mineral: r.mineralID.designMineral,
                kind: r.kind,
                period: r.period,
                schedule: r.schedule,
                noteLabel: r.noteLabel,
                sortOrder: r.sortOrder,
                streak: streakInfo.current,
                bestStreak: streakInfo.best,
                isResting: r.isResting,
                isArchived: r.isArchived,
                createdAt: r.createdAt,
                reminder: r.reminder,
                healthMetric: r.healthMetric,
                locationTrigger: r.locationTrigger
            )
            if r.isArchived {
                archivedList.append(snapshot)
            } else {
                activeList.append(snapshot)
            }
        }

        entriesIndex = newEntries
        relapsesIndex = newRelapses
        vacationsIndex = newVacations
        focusIndex = newFocus
        repairedDayKeys = newRepaired
        habits = activeList
        archivedHabits = archivedList
        defaultWallCache = buildWallCache(forYear: nil, filterHabitID: nil)

        if syncWidgets {
            publishWidgetSnapshot()
        }
    }

    /// 获取预计算的墙面数据：默认视图（近一年 + 全部习惯）直接 O(1) 返回缓存，零主线程开销。
    func wallData(forYear year: Int?, filterHabitID: UUID?) -> PrecomputedWall {
        if year == nil && filterHabitID == nil {
            return defaultWallCache
        }
        return buildWallCache(forYear: year, filterHabitID: filterHabitID)
    }

    private func buildWallCache(forYear year: Int?, filterHabitID: UUID?) -> PrecomputedWall {
        let months = wallMonths(forYear: year)
        let filterHabit = filterHabitID.flatMap { habit(id: $0) }
        var map: [Int: PrecomputedBrick] = [:]
        map.reserveCapacity(370)
        var built = 0
        var perfect = 0

        for month in months {
            for day in month.days {
                let brickLayers = layers(day: day, filterHabitID: filterHabitID)
                let perfectDay: Bool
                let repairedDay: Bool
                let restingDay: Bool

                if let fh = filterHabit {
                    let f = fraction(fh, day: day)
                    perfectDay = false
                    repairedDay = isRepaired(fh, day: day)
                    restingDay = f <= 0 && isResting(fh, day: day)
                    if f > 0 { built += 1 }
                } else {
                    perfectDay = isPerfect(day: day)
                    repairedDay = isRepaired(day: day)
                    restingDay = isGlobalRest(day: day)
                    if brickLayers.contains(where: { $0.amount > 0 }) { built += 1 }
                    if perfectDay { perfect += 1 }
                }

                map[day] = PrecomputedBrick(
                    dayOffset: day,
                    layers: brickLayers,
                    isToday: day == 0,
                    isPerfect: perfectDay,
                    isRepaired: repairedDay,
                    isResting: restingDay,
                    hasJournal: hasJournal(day: day)
                )
            }
        }
        return PrecomputedWall(months: months, bricksByDay: map, builtCount: built, perfectCount: perfect)
    }

    // MARK: - Reading

    func dayKey(for offset: Int) -> String {
        DayCalendar.dayKey(offset: offset, from: referenceDate)
    }

    func habit(id: UUID) -> HabitSnapshot? {
        habits.first { $0.id == id } ?? archivedHabits.first { $0.id == id }
    }

    /// 某一天是否全天休息。
    func isGlobalRest(day: Int) -> Bool {
        globalRestDayKeys.contains(dayKey(for: day))
    }

    /// 某一天某个习惯是否处于休息 / 假期。
    func isResting(_ h: HabitSnapshot, day: Int? = nil) -> Bool {
        let d = day ?? selectedDay
        let key = dayKey(for: d)
        let todayKey = dayKey(for: 0)
        return HabitEngine.isResting(
            dayKey: key,
            habitCurrentlyResting: h.isResting,
            todayKey: todayKey,
            vacations: vacationsIndex[h.id] ?? [],
            globalRestDayKeys: globalRestDayKeys
        )
    }

    /// 某一天某个习惯是否在执行周期内。
    func isDue(_ h: HabitSnapshot, day: Int? = nil) -> Bool {
        let d = day ?? selectedDay
        if h.kind.isAbstain { return false }
        let date = DayCalendar.date(offset: d, from: referenceDate)
        return h.schedule.isDue(on: date)
    }

    /// 某一天计入"今日完成度与完美日"的习惯列表。
    func tracked(on day: Int) -> [HabitSnapshot] {
        habits.filter { h in
            !h.kind.isAbstain && !isResting(h, day: day) && isDue(h, day: day)
        }
    }

    var tracked: [HabitSnapshot] { tracked(on: selectedDay) }

    func raw(_ h: HabitSnapshot, day: Int? = nil) -> Double {
        let key = dayKey(for: day ?? selectedDay)
        return entriesIndex[h.id]?[key]?.value ?? 0
    }

    func entry(_ h: HabitSnapshot, day: Int? = nil) -> EntryValueSnapshot? {
        let key = dayKey(for: day ?? selectedDay)
        return entriesIndex[h.id]?[key]
    }

    func completedStepsMask(_ h: HabitSnapshot, day: Int? = nil) -> Int {
        let key = dayKey(for: day ?? selectedDay)
        if let e = entriesIndex[h.id]?[key] {
            if e.completedStepsMask != 0 { return e.completedStepsMask }
            let count = Int(e.value)
            return count > 0 ? ((1 << min(count, 30)) - 1) : 0
        }
        return 0
    }

    func fraction(_ h: HabitSnapshot, day: Int? = nil) -> Double {
        let d = day ?? selectedDay
        let ref = DayCalendar.date(offset: d, from: referenceDate)
        if case .abstain = h.kind {
            // 今日主地层使用距下一里程碑进度；历史与热力图使用按日坚持状态（见 abstainDayState）
            if day == nil {
                return HabitEngine.fraction(kind: h.kind, value: 0, referenceDate: ref)
            }
            return abstainDayFraction(h, day: d)
        }
        return HabitEngine.fraction(kind: h.kind, value: raw(h, day: d), referenceDate: ref)
    }

    /// 戒除类在历史某一天是否处于坚持期（涵盖当前段与历史破戒前的坚持段）。
    func abstainDayFraction(_ h: HabitSnapshot, day: Int) -> Double {
        guard case .abstain(let since, _) = h.kind else { return 0 }
        let cal = DayCalendar.calendar
        let target = cal.startOfDay(for: DayCalendar.date(offset: day, from: referenceDate, calendar: cal))
        let sinceStart = cal.startOfDay(for: since)
        if target >= sinceStart && target <= cal.startOfDay(for: referenceDate) {
            return 1.0
        }
        for rel in (relapsesIndex[h.id] ?? []) {
            let relDay = cal.startOfDay(for: rel.occurredAt)
            if target == relDay { return 0 } // 破戒日：由金线标记
            let spanStart = cal.date(byAdding: .day, value: -rel.previousDays, to: relDay) ?? relDay
            if target >= spanStart && target < relDay {
                return 1.0
            }
        }
        return 0
    }

    /// 戒除类某一天是否是破戒日（在热力图上呈现金缮金内描边）。
    func isAbstainRelapseDay(_ h: HabitSnapshot, day: Int) -> Bool {
        guard h.kind.isAbstain else { return false }
        let key = dayKey(for: day)
        return (relapsesIndex[h.id] ?? []).contains {
            DayCalendar.dayKey(for: $0.occurredAt) == key
        }
    }

    static func milestone(after days: Int) -> Int {
        HabitEngine.abstainMilestone(after: days)
    }

    func abstainDays(_ h: HabitSnapshot, day: Int? = nil) -> Int {
        guard case .abstain(let since, _) = h.kind else { return 0 }
        let ref = DayCalendar.date(offset: day ?? selectedDay, from: referenceDate)
        return HabitEngine.abstainDays(since: since, on: ref)
    }

    func weeklyProgress(_ h: HabitSnapshot, day: Int? = nil) -> (done: Int, target: Int)? {
        HabitEngine.weeklyProgress(
            for: day ?? selectedDay,
            kind: h.kind,
            schedule: h.schedule,
            entriesByDayKey: entriesIndex[h.id] ?? [:],
            referenceDate: referenceDate
        )
    }

    func monthlyProgress(_ h: HabitSnapshot, day: Int? = nil) -> (done: Int, target: Int)? {
        HabitEngine.monthlyProgress(
            for: day ?? selectedDay,
            kind: h.kind,
            schedule: h.schedule,
            entriesByDayKey: entriesIndex[h.id] ?? [:],
            referenceDate: referenceDate
        )
    }

    func isRepaired(day: Int) -> Bool {
        repairedDayKeys.contains(dayKey(for: day))
    }

    func isRepaired(_ h: HabitSnapshot, day: Int) -> Bool {
        entriesIndex[h.id]?[dayKey(for: day)]?.isRepaired ?? false
    }

    func hasJournal(day: Int) -> Bool {
        notesIndex[dayKey(for: day)]?.hasContent ?? false
    }

    func note(for day: Int) -> DayNoteSnapshot {
        let key = dayKey(for: day)
        return notesIndex[key] ?? DayNoteSnapshot(dayKey: key)
    }

    func isPerfect(day: Int) -> Bool {
        guard day <= 0, !isGlobalRest(day: day) else { return false }
        let t = tracked(on: day)
        return !t.isEmpty && t.allSatisfy { fraction($0, day: day) >= 1 }
    }

    func remaining(day: Int) -> Int {
        tracked(on: day).filter { fraction($0, day: day) < 1 }.count
    }

    func layers(day: Int, filterHabitID: UUID? = nil) -> [BrickLayer] {
        guard day <= 0 else { return [] }
        let list: [HabitSnapshot]
        if let filterID = filterHabitID, let h = habit(id: filterID) {
            list = [h]
        } else {
            // 当日计划执行的习惯 + 即使在休息/非计划日也额外打卡的习惯，完整呈现在砖面上
            list = habits.filter { h in
                !h.kind.isAbstain && ((!isResting(h, day: day) && isDue(h, day: day)) || raw(h, day: day) > 0)
            }
        }
        return list.map { BrickLayer(mineral: $0.mineral, amount: fraction($0, day: day)) }
    }

    func weekOffsets(containing offset: Int? = nil) -> [Int] {
        DayCalendar.weekOffsets(containing: offset ?? weekAnchorOffset, reference: referenceDate)
    }

    var builtCount: Int { builtCount(inYear: nil) }

    func builtCount(inYear year: Int?, filterHabitID: UUID? = nil) -> Int {
        let days = wallDayOffsets(forYear: year)
        return days.filter { d in
            if let fid = filterHabitID, let h = habit(id: fid) {
                return fraction(h, day: d) > 0
            }
            return tracked(on: d).contains { fraction($0, day: d) > 0 }
        }.count
    }

    var perfectCount: Int { perfectCount(inYear: nil) }

    func perfectCount(inYear year: Int?) -> Int {
        wallDayOffsets(forYear: year).filter { isPerfect(day: $0) }.count
    }

    func availableYears() -> [Int] {
        let currentYear = DayCalendar.calendar.component(.year, from: referenceDate)
        var years: Set<Int> = [currentYear]
        for map in entriesIndex.values {
            for key in map.keys where key.count >= 4 {
                if let y = Int(key.prefix(4)), y <= currentYear { years.insert(y) }
            }
        }
        return years.sorted(by: >)
    }

    private func wallDayOffsets(forYear year: Int?) -> [Int] {
        guard let year else { return Array(-364...0) }
        let cal = DayCalendar.calendar
        let currentYear = cal.component(.year, from: referenceDate)
        guard let jan1 = DayCalendar.date(fromDayKey: String(format: "%04d-01-01", year), calendar: cal) else {
            return Array(-364...0)
        }
        let endDate: Date
        if year == currentYear {
            endDate = DayCalendar.startOfDay(referenceDate, calendar: cal)
        } else {
            endDate = DayCalendar.date(fromDayKey: String(format: "%04d-12-31", year), calendar: cal) ?? referenceDate
        }
        let startOffset = DayCalendar.offset(of: jan1, from: referenceDate, calendar: cal)
        let endOffset = min(0, DayCalendar.offset(of: endDate, from: referenceDate, calendar: cal))
        guard startOffset <= endOffset else { return [] }
        return Array(startOffset...endOffset)
    }

    func wallMonths(forYear year: Int? = nil) -> [WallMonth] {
        let cal = DayCalendar.calendar
        let offsets = wallDayOffsets(forYear: year)
        var result: [WallMonth] = []
        var bucket: [Int] = []
        var key: (Int, Int)?
        func flush() {
            guard let k = key, let first = bucket.first else { return }
            result.append(WallMonth(
                id: "\(k.0)-\(k.1)",
                title: DayCalendar.monthNames[k.1 - 1],
                year: k.0,
                month: k.1,
                leadingBlanks: DayCalendar.mondayIndex(DayCalendar.date(offset: first, from: referenceDate, calendar: cal), calendar: cal),
                days: bucket
            ))
        }
        for d in offsets {
            let date = DayCalendar.date(offset: d, from: referenceDate, calendar: cal)
            let k = (cal.component(.year, from: date), cal.component(.month, from: date))
            if key == nil || key! != k {
                flush()
                key = k
                bucket = []
            }
            bucket.append(d)
        }
        flush()
        return result
    }

    // MARK: - Habit Folio Analytics

    func history(of h: HabitSnapshot, days: Int = 182) -> [MosaicCell] {
        let start = -(days - 1)
        let startDate = DayCalendar.date(offset: start, from: referenceDate)
        var cells = Array(repeating: MosaicCell(.blank), count: DayCalendar.mondayIndex(startDate))
        for d in start...0 {
            let key = dayKey(for: d)
            let journal = hasJournal(day: d)
            let v = raw(h, day: d)
            let f = fraction(h, day: d)
            if isResting(h, day: d) && f <= 0 {
                cells.append(MosaicCell(.resting, hasJournal: journal))
            } else {
                let badge: String?
                switch h.kind {
                case .check: badge = f >= 1 ? "✓" : nil
                case .quantity: badge = v > 0 ? DayCalendar.number(v) : nil
                case .checklist: badge = v > 0 ? "\(Int(v))" : nil
                case .abstain: badge = f >= 1 ? "✓" : nil
                }
                let repaired = (entriesIndex[h.id]?[key]?.isRepaired ?? false) || isAbstainRelapseDay(h, day: d)
                cells.append(MosaicCell(
                    .value(f),
                    repaired: repaired,
                    hasJournal: journal,
                    badgeText: badge
                ))
            }
        }
        while cells.count % 7 != 0 { cells.append(MosaicCell(.future)) }
        return cells
    }

    func strength(of h: HabitSnapshot) -> [StrengthPoint] {
        HabitEngine.strengthSeries(
            kind: h.kind,
            schedule: h.schedule,
            entriesByDayKey: entriesIndex[h.id] ?? [:],
            vacations: vacationsIndex[h.id] ?? [],
            globalRestDayKeys: globalRestDayKeys,
            habitCurrentlyResting: h.isResting,
            referenceDate: referenceDate
        )
    }

    func runs(of h: HabitSnapshot) -> [StreakRun] {
        HabitEngine.kintsugiRuns(
            kind: h.kind,
            schedule: h.schedule,
            entriesByDayKey: entriesIndex[h.id] ?? [:],
            vacations: vacationsIndex[h.id] ?? [],
            globalRestDayKeys: globalRestDayKeys,
            habitCurrentlyResting: h.isResting,
            referenceDate: referenceDate
        )
    }

    func monthlyRates(of h: HabitSnapshot, months: Int = 6) -> [MonthlyRatePoint] {
        HabitEngine.monthlyRates(
            kind: h.kind,
            schedule: h.schedule,
            entriesByDayKey: entriesIndex[h.id] ?? [:],
            vacations: vacationsIndex[h.id] ?? [],
            globalRestDayKeys: globalRestDayKeys,
            months: months,
            referenceDate: referenceDate
        )
    }

    func timeOfDay(of h: HabitSnapshot) -> (points: [TimeOfDayPoint], summary: String?) {
        HabitEngine.timeOfDayInsights(entriesByDayKey: entriesIndex[h.id] ?? [:])
    }

    func relapses(of h: HabitSnapshot) -> [RelapseSnapshot] {
        relapsesIndex[h.id] ?? []
    }

    func vacations(of h: HabitSnapshot) -> [VacationSnapshot] {
        vacationsIndex[h.id] ?? []
    }

    func totalCompletedDays(of h: HabitSnapshot, inYear year: Int? = nil) -> Int {
        if case .abstain = h.kind {
            if let year {
                return wallDayOffsets(forYear: year).filter { abstainDayFraction(h, day: $0) >= 1 }.count
            }
            let current = abstainDays(h, day: 0)
            let past = (relapsesIndex[h.id] ?? []).reduce(0) { $0 + $1.previousDays }
            return current + past
        }
        let map = entriesIndex[h.id] ?? [:]
        if let year {
            let prefix = "\(year)-"
            return map.filter { $0.key.hasPrefix(prefix) && HabitEngine.fraction(kind: h.kind, value: $0.value.value) >= 1 }.count
        }
        return map.values.filter { HabitEngine.fraction(kind: h.kind, value: $0.value) >= 1 }.count
    }

    func recent30Rate(of h: HabitSnapshot) -> Int {
        if case .abstain = h.kind {
            let sum = (-29...0).reduce(0.0) { $0 + fraction(h, day: $1) }
            return Int((sum / 30.0 * 100.0).rounded())
        }
        var completedSum = 0.0
        var dueDays = 0
        for d in -29...0 {
            let f = fraction(h, day: d)
            let resting = isResting(h, day: d)
            if resting {
                if f > 0 { completedSum += f }
                continue
            }
            if isDue(h, day: d) {
                dueDays += 1
                completedSum += f
            } else if f > 0 {
                completedSum += f
            }
        }
        let denominator: Double
        switch h.schedule {
        case .weeklyCount(let n):
            denominator = max(1, Double(dueDays) / 7.0 * Double(n))
        case .monthlyCount(let n):
            denominator = Double(max(1, n))
        default:
            denominator = Double(max(1, dueDays))
        }
        guard dueDays > 0 || completedSum > 0 else { return 0 }
        return Int(min(100, (completedSum / denominator) * 100.0).rounded())
    }

    func totalFocusMinutes(of h: HabitSnapshot) -> Int {
        let seconds = (focusIndex[h.id] ?? []).reduce(0) { $0 + $1.durationSeconds }
        return seconds / 60
    }

    // MARK: - Writing: Check-ins

    enum Outcome: Equatable { case progressed(Double), completed, goalReached, undone, perfectDay, ignored }

    @discardableResult
    func act(_ h: HabitSnapshot, day: Int? = nil) -> Outcome {
        let targetDay = day ?? selectedDay
        guard !isResting(h, day: targetDay), targetDay <= 0 else { return .ignored }
        let wasPerfect = isPerfect(day: targetDay)
        let current = raw(h, day: targetDay)
        let outcome: Outcome

        switch h.kind {
        case .check:
            if current > 0 {
                persistEntry(habitID: h.id, day: targetDay, value: 0, mask: 0)
                return .undone
            }
            persistEntry(habitID: h.id, day: targetDay, value: 1, mask: 0)
            outcome = .completed

        case .quantity(let target, let step, _):
            let newValue = current + step
            persistEntry(habitID: h.id, day: targetDay, value: newValue, mask: 0)
            outcome = current < target && newValue >= target
                ? .goalReached
                : .progressed(target > 0 ? min(1, newValue / target) : 0)

        case .checklist(let steps):
            let total = steps.count
            guard total > 0 else { return .ignored }
            var mask = completedStepsMask(h, day: targetDay)
            if Int(current) >= total {
                persistEntry(habitID: h.id, day: targetDay, value: 0, mask: 0)
                return .undone
            }
            // 点亮第一个尚未完成的步骤
            if let nextIdx = (0..<total).first(where: { (mask & (1 << $0)) == 0 }) {
                mask |= (1 << nextIdx)
            }
            let doneCount = (0..<total).filter { (mask & (1 << $0)) != 0 }.count
            persistEntry(habitID: h.id, day: targetDay, value: Double(doneCount), mask: mask)
            outcome = doneCount >= total ? .goalReached : .progressed(Double(doneCount) / Double(total))

        case .abstain:
            return .ignored
        }

        if !wasPerfect && isPerfect(day: targetDay) {
            perfectShimmerToken += 1
            return .perfectDay
        }
        return outcome
    }

    /// 量化习惯横向拖拽或直接设定具体数值。
    @discardableResult
    func setQuantity(_ h: HabitSnapshot, value: Double, day: Int? = nil) -> Outcome {
        let targetDay = day ?? selectedDay
        guard case .quantity(let target, _, _) = h.kind, !isResting(h, day: targetDay), targetDay <= 0 else {
            return .ignored
        }
        let wasPerfect = isPerfect(day: targetDay)
        let current = raw(h, day: targetDay)
        let clamped = max(0, value)
        persistEntry(habitID: h.id, day: targetDay, value: clamped, mask: 0)

        if !wasPerfect && isPerfect(day: targetDay) {
            perfectShimmerToken += 1
            return .perfectDay
        }
        if clamped == 0 && current > 0 { return .undone }
        if current < target && clamped >= target { return .goalReached }
        return .progressed(target > 0 ? min(1, clamped / target) : 0)
    }

    /// 清单习惯逐项切换某一步。
    @discardableResult
    func toggleChecklistStep(_ h: HabitSnapshot, stepIndex: Int, day: Int? = nil) -> Outcome {
        let targetDay = day ?? selectedDay
        guard case .checklist(let steps) = h.kind, stepIndex >= 0, stepIndex < steps.count,
              !isResting(h, day: targetDay), targetDay <= 0 else {
            return .ignored
        }
        let wasPerfect = isPerfect(day: targetDay)
        var mask = completedStepsMask(h, day: targetDay)
        let bit = 1 << stepIndex
        let turningOn = (mask & bit) == 0
        if turningOn { mask |= bit } else { mask &= ~bit }
        let doneCount = (0..<steps.count).filter { (mask & (1 << $0)) != 0 }.count
        persistEntry(habitID: h.id, day: targetDay, value: Double(doneCount), mask: mask)

        if !wasPerfect && isPerfect(day: targetDay) {
            perfectShimmerToken += 1
            return .perfectDay
        }
        if !turningOn { return .undone }
        return doneCount >= steps.count ? .goalReached : .progressed(Double(doneCount) / Double(steps.count))
    }

    /// 专注计时完成后记录会话并计入习惯进度。
    func completeFromFocus(_ h: HabitSnapshot?, durationSeconds: Int, mode: FocusModeKind) {
        let todayKey = dayKey(for: 0)
        let minutes = max(1, Int((Double(durationSeconds) / 60.0).rounded()))
        if let h, let record = fetchRecord(id: h.id) {
            let session = FocusSession(
                dayKey: todayKey,
                startedAt: referenceDate.addingTimeInterval(-TimeInterval(durationSeconds)),
                durationSeconds: durationSeconds,
                mode: mode,
                habit: record
            )
            context.insert(session)

            switch h.kind {
            case .check:
                persistEntry(habitID: h.id, day: 0, value: 1, mask: 0)
            case .quantity(_, let step, let unit):
                let delta = (unit == "分钟" || unit == "min") ? Double(minutes) : step
                persistEntry(habitID: h.id, day: 0, value: raw(h, day: 0) + delta, mask: 0)
            case .checklist(let steps):
                let next = min(Double(steps.count), raw(h, day: 0) + 1)
                let mask = next > 0 ? ((1 << Int(next)) - 1) : 0
                persistEntry(habitID: h.id, day: 0, value: next, mask: mask)
            case .abstain:
                break
            }
            try? context.save()
            reload()
        } else {
            let session = FocusSession(
                dayKey: todayKey,
                startedAt: referenceDate.addingTimeInterval(-TimeInterval(durationSeconds)),
                durationSeconds: durationSeconds,
                mode: mode,
                habit: nil
            )
            context.insert(session)
            try? context.save()
            reload()
        }
    }

    private func persistEntry(habitID: UUID, day: Int, value: Double, mask: Int) {
        guard let record = fetchRecord(id: habitID) else { return }
        let key = dayKey(for: day)
        let isRepair = day < 0
        let existing = (record.entries ?? []).first { $0.dayKey == key }

        if value <= 0 {
            if let existing {
                context.delete(existing)
            }
        } else if let existing {
            existing.value = value
            existing.completedStepsMask = mask
            if isRepair { existing.isRepaired = true }
            if existing.completedAt == nil { existing.completedAt = referenceDate }
            existing.updatedAt = referenceDate
        } else {
            let entry = HabitEntry(
                dayKey: key,
                value: value,
                completedStepsMask: mask,
                isRepaired: isRepair,
                completedAt: isRepair ? nil : referenceDate,
                updatedAt: referenceDate,
                habit: record
            )
            context.insert(entry)
        }
        try? context.save()
        reload()
    }

    // MARK: - Writing: Abstain Relapse & Vacations

    /// 金缮破戒复盘：保留上一段坚持历史，以金线衔接新的一段。
    func recordAbstainRelapse(_ h: HabitSnapshot, reflection: String) {
        guard case .abstain(let since, let oldBest) = h.kind,
              let record = fetchRecord(id: h.id) else { return }
        let prevDays = HabitEngine.abstainDays(since: since, on: referenceDate)
        let newBest = max(oldBest, prevDays)
        let relapse = AbstainRelapse(
            occurredAt: referenceDate,
            previousDays: prevDays,
            reflection: reflection.trimmingCharacters(in: .whitespacesAndNewlines),
            habit: record
        )
        context.insert(relapse)
        record.applyKind(.abstain(since: DayCalendar.startOfDay(referenceDate), previousBest: newBest))
        try? context.save()
        reload()
    }

    /// 开启或结束某个习惯的假期 / 休息模式。
    func setHabitResting(_ h: HabitSnapshot, resting: Bool, reason: String = "") {
        guard let record = fetchRecord(id: h.id) else { return }
        let todayKey = dayKey(for: 0)
        record.isResting = resting
        if resting {
            let hasOpen = (record.vacations ?? []).contains { $0.endDayKey == nil }
            if !hasOpen {
                let vac = HabitVacation(startDayKey: todayKey, endDayKey: nil, reason: reason, habit: record)
                context.insert(vac)
            }
        } else {
            for vac in (record.vacations ?? []) where vac.endDayKey == nil {
                if vac.startDayKey >= todayKey {
                    context.delete(vac)
                } else {
                    vac.endDayKey = dayKey(for: -1)
                }
            }
        }
        try? context.save()
        reload()
    }

    /// 切换某一天的全天休息标记。
    func setGlobalRest(day: Int, resting: Bool) {
        let key = dayKey(for: day)
        let noteRecord = fetchOrCreateNote(dayKey: key)
        noteRecord.isGlobalRest = resting
        noteRecord.updatedAt = referenceDate
        cleanupNoteIfEmpty(noteRecord)
        try? context.save()
        reload()
    }

    // MARK: - Writing: Journal & Photos

    func saveJournal(day: Int, text: String, photoData: Data?) {
        let key = dayKey(for: day)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = fetchNote(dayKey: key)
        if trimmed.isEmpty && photoData == nil && !(existing?.isGlobalRest ?? false) {
            if let existing { context.delete(existing) }
        } else {
            let record = existing ?? {
                let n = DayNote(dayKey: key)
                context.insert(n)
                return n
            }()
            record.text = text
            record.photoData = photoData
            record.updatedAt = referenceDate
        }
        try? context.save()
        reload()
    }

    // MARK: - Writing: Habit CRUD, Archive, Reorder

    @discardableResult
    func add(_ h: HabitSnapshot) -> HabitSnapshot {
        let nextOrder = (habits.map(\.sortOrder).max() ?? -1) + 1
        let record = HabitRecord(
            id: h.id,
            name: h.name,
            symbol: h.symbol,
            mineralID: h.mineral.coreID,
            kind: h.kind,
            period: h.period,
            schedule: h.schedule,
            noteLabel: h.noteLabel,
            sortOrder: nextOrder,
            isResting: h.isResting,
            isArchived: false,
            createdAt: referenceDate,
            reminder: h.reminder,
            healthMetric: h.healthMetric,
            locationTrigger: h.locationTrigger
        )
        context.insert(record)
        try? context.save()
        reload()
        return habit(id: h.id) ?? h
    }

    func update(_ h: HabitSnapshot) {
        guard let record = fetchRecord(id: h.id) else { return }
        record.name = h.name
        record.symbol = h.symbol
        record.mineralID = h.mineral.coreID
        record.applyKind(h.kind)
        record.period = h.period
        record.applySchedule(h.schedule)
        record.noteLabel = h.noteLabel
        record.reminder = h.reminder
        record.healthMetric = h.healthMetric
        record.applyLocationTrigger(h.locationTrigger)
        try? context.save()
        reload()
    }

    func setArchived(_ h: HabitSnapshot, archived: Bool) {
        guard let record = fetchRecord(id: h.id) else { return }
        record.isArchived = archived
        if archived { record.isResting = false }
        try? context.save()
        reload()
    }

    func delete(_ h: HabitSnapshot) {
        guard let record = fetchRecord(id: h.id) else { return }
        context.delete(record)
        try? context.save()
        reload()
    }

    /// 拖拽重排某个时段内的习惯顺序（也支持跨时段移动）。
    func reorder(orderedIDs: [UUID], in period: HabitPeriod) {
        let records = (try? context.fetch(FetchDescriptor<HabitRecord>())) ?? []
        let byID = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0) })
        for (idx, id) in orderedIDs.enumerated() {
            if let r = byID[id] {
                r.period = period
                r.sortOrder = idx
            }
        }
        try? context.save()
        reload()
    }

    /// 加载示例习惯（供首次体验空态时使用）。
    func loadSampleData() {
        guard habits.isEmpty && archivedHabits.isEmpty else { return }
        SampleDataSeeder.seed(into: context, referenceDate: referenceDate)
        reload()
    }

    /// 清理示例数据遗留的 DayNote（仅当用户已清空全部习惯时调用）。
    func clearLeftoverNotesIfNoHabits() {
        guard habits.isEmpty && archivedHabits.isEmpty else { return }
        let notes = (try? context.fetch(FetchDescriptor<DayNote>())) ?? []
        for n in notes {
            context.delete(n)
        }
        try? context.save()
        reload()
    }

    // MARK: - Backup Export / Import

    func makeBackupDocument() -> BackupCodec.BackupDocument {
        let records = (try? context.fetch(FetchDescriptor<HabitRecord>(
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]
        ))) ?? []
        let notes = (try? context.fetch(FetchDescriptor<DayNote>())) ?? []

        let habitDTOs = records.map { r in
            BackupCodec.HabitDTO(
                id: r.id,
                name: r.name,
                symbol: r.symbol,
                mineralID: r.mineralID,
                kind: r.kind,
                period: r.period,
                schedule: r.schedule,
                noteLabel: r.noteLabel,
                sortOrder: r.sortOrder,
                isResting: r.isResting,
                isArchived: r.isArchived,
                createdAt: r.createdAt,
                reminder: r.reminder,
                healthMetric: r.healthMetric,
                locationTrigger: r.locationTrigger,
                entries: (r.entries ?? []).map {
                    EntryValueSnapshot(dayKey: $0.dayKey, value: $0.value, completedStepsMask: $0.completedStepsMask,
                                       isRepaired: $0.isRepaired, completedAt: $0.completedAt)
                },
                relapses: (r.relapses ?? []).map {
                    RelapseSnapshot(id: $0.id, occurredAt: $0.occurredAt, previousDays: $0.previousDays, reflection: $0.reflection)
                },
                vacations: (r.vacations ?? []).map {
                    VacationSnapshot(id: $0.id, startDayKey: $0.startDayKey, endDayKey: $0.endDayKey, reason: $0.reason)
                },
                focusSessions: (r.focusSessions ?? []).map {
                    FocusSessionSnapshot(id: $0.id, habitID: r.id, dayKey: $0.dayKey, startedAt: $0.startedAt,
                                         durationSeconds: $0.durationSeconds, mode: $0.mode)
                }
            )
        }
        let noteDTOs = notes.map { n in
            BackupCodec.DayNoteDTO(
                dayKey: n.dayKey,
                text: n.text,
                photoBase64: n.photoData?.base64EncodedString(),
                isGlobalRest: n.isGlobalRest
            )
        }
        return BackupCodec.BackupDocument(habits: habitDTOs, notes: noteDTOs)
    }

    func exportJSONData() throws -> Data {
        try BackupCodec.encodeJSON(makeBackupDocument())
    }

    func exportCSVData() -> Data {
        BackupCodec.encodeCSV(makeBackupDocument())
    }

    /// 导入备份文档（按 ID 合并，不丢弃用户现有记录）。
    func importBackupData(_ data: Data) throws -> (habitsImported: Int, entriesImported: Int) {
        let doc = try BackupCodec.decodeJSON(data)
        var habitsCount = 0
        var entriesCount = 0

        for dto in doc.habits {
            let record: HabitRecord
            if let existing = fetchRecord(id: dto.id) {
                record = existing
            } else {
                record = HabitRecord(
                    id: dto.id,
                    name: dto.name,
                    symbol: dto.symbol,
                    mineralID: dto.mineralID,
                    kind: dto.kind,
                    period: dto.period,
                    schedule: dto.schedule,
                    noteLabel: dto.noteLabel,
                    sortOrder: dto.sortOrder,
                    isResting: dto.isResting,
                    isArchived: dto.isArchived,
                    createdAt: dto.createdAt,
                    reminder: dto.reminder,
                    healthMetric: dto.healthMetric,
                    locationTrigger: dto.locationTrigger
                )
                context.insert(record)
                habitsCount += 1
            }

            let existingKeys = Set((record.entries ?? []).map(\.dayKey))
            for e in dto.entries where !existingKeys.contains(e.dayKey) {
                let entry = HabitEntry(
                    dayKey: e.dayKey,
                    value: e.value,
                    completedStepsMask: e.completedStepsMask,
                    isRepaired: e.isRepaired,
                    completedAt: e.completedAt,
                    habit: record
                )
                context.insert(entry)
                entriesCount += 1
            }
            let existingRelapseIDs = Set((record.relapses ?? []).map(\.id))
            for r in dto.relapses where !existingRelapseIDs.contains(r.id) {
                context.insert(AbstainRelapse(id: r.id, occurredAt: r.occurredAt, previousDays: r.previousDays, reflection: r.reflection, habit: record))
            }
            let existingVacIDs = Set((record.vacations ?? []).map(\.id))
            for v in dto.vacations where !existingVacIDs.contains(v.id) {
                context.insert(HabitVacation(id: v.id, startDayKey: v.startDayKey, endDayKey: v.endDayKey, reason: v.reason, habit: record))
            }
            let existingFocusIDs = Set((record.focusSessions ?? []).map(\.id))
            for f in dto.focusSessions where !existingFocusIDs.contains(f.id) {
                context.insert(FocusSession(id: f.id, dayKey: f.dayKey, startedAt: f.startedAt, durationSeconds: f.durationSeconds, mode: f.mode, habit: record))
            }
        }

        for n in doc.notes {
            if fetchNote(dayKey: n.dayKey) == nil {
                let photo = n.photoBase64.flatMap { Data(base64Encoded: $0) }
                context.insert(DayNote(dayKey: n.dayKey, text: n.text, photoData: photo, isGlobalRest: n.isGlobalRest))
            }
        }

        try context.save()
        reload()
        return (habitsCount, entriesCount)
    }

    // MARK: - Widget & External Sync

    func drainPendingWidgetActions() {
        let actions = WidgetBridge.loadPendingActions()
        guard !actions.isEmpty else { return }
        WidgetBridge.clearPendingActions()
        for action in actions {
            guard let h = habit(id: action.habitID) else { continue }
            let dayOffset = DayCalendar.offset(ofDayKey: action.dayKey, from: referenceDate) ?? 0
            if let delta = action.delta {
                setQuantity(h, value: raw(h, day: dayOffset) + delta, day: dayOffset)
            } else {
                act(h, day: dayOffset)
            }
        }
    }

    func publishWidgetSnapshot() {
        let todayKey = dayKey(for: 0)
        let todayLayers = layers(day: 0).map {
            WidgetSnapshotPayload.BrickLayerDTO(mineralID: $0.mineral.coreID, amount: $0.amount)
        }
        let weekDTOs: [WidgetSnapshotPayload.WeekDayDTO] = DayCalendar.weekOffsets(containing: 0, reference: referenceDate).map { d in
            let date = DayCalendar.date(offset: d, from: referenceDate)
            let dayLayers = layers(day: d).map {
                WidgetSnapshotPayload.BrickLayerDTO(mineralID: $0.mineral.coreID, amount: $0.amount)
            }
            return WidgetSnapshotPayload.WeekDayDTO(
                dayKey: DayCalendar.dayKey(for: date),
                weekdayShort: DayCalendar.weekdayShort(date),
                isToday: d == 0,
                isFuture: d > 0,
                isPerfect: isPerfect(day: d),
                isRepaired: isRepaired(day: d),
                isResting: isGlobalRest(day: d),
                layers: dayLayers
            )
        }
        let habitDTOs: [WidgetSnapshotPayload.HabitItemDTO] = habits.filter { !$0.kind.isAbstain }.map { h in
            let (target, step, unit): (Double, Double, String)
            switch h.kind {
            case .check: (target, step, unit) = (1, 1, "")
            case .quantity(let t, let s, let u): (target, step, unit) = (t, s, u)
            case .checklist(let steps): (target, step, unit) = (Double(steps.count), 1, "步")
            case .abstain: (target, step, unit) = (1, 1, "天")
            }
            var heat: [Double] = []
            var rep: [Bool] = []
            var rest: [Bool] = []
            heat.reserveCapacity(112)
            rep.reserveCapacity(112)
            rest.reserveCapacity(112)
            for d in -111...0 {
                heat.append(fraction(h, day: d))
                rep.append(isRepaired(h, day: d))
                rest.append(isResting(h, day: d))
            }
            return WidgetSnapshotPayload.HabitItemDTO(
                id: h.id,
                name: h.name,
                symbol: h.symbol,
                mineralID: h.mineral.coreID,
                kindCode: h.kind.kindCode,
                currentValue: raw(h, day: 0),
                targetValue: target,
                stepValue: step,
                unit: unit,
                fraction: fraction(h, day: 0),
                streak: h.streak,
                bestStreak: h.bestStreak,
                isResting: isResting(h, day: 0),
                recent112Days: heat,
                recent112Repaired: rep,
                recent112Resting: rest
            )
        }
        let payload = WidgetSnapshotPayload(
            updatedAt: referenceDate,
            todayKey: todayKey,
            todayLayers: todayLayers,
            week: weekDTOs,
            habits: habitDTOs
        )
        WidgetBridge.save(payload)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Private Fetch Helpers

    private func fetchRecord(id: UUID) -> HabitRecord? {
        var desc = FetchDescriptor<HabitRecord>(predicate: #Predicate { $0.id == id })
        desc.fetchLimit = 1
        return (try? context.fetch(desc))?.first
    }

    private func fetchNote(dayKey: String) -> DayNote? {
        var desc = FetchDescriptor<DayNote>(predicate: #Predicate { $0.dayKey == dayKey })
        desc.fetchLimit = 1
        return (try? context.fetch(desc))?.first
    }

    private func fetchOrCreateNote(dayKey: String) -> DayNote {
        if let existing = fetchNote(dayKey: dayKey) { return existing }
        let note = DayNote(dayKey: dayKey)
        context.insert(note)
        return note
    }

    private func cleanupNoteIfEmpty(_ note: DayNote) {
        if note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && note.photoData == nil && !note.isGlobalRest {
            context.delete(note)
        }
    }
}
