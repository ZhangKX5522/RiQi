import Foundation

/// 纯函数领域引擎：完成度、周期调度、连胜与最佳纪录、习惯强度、金缮分段、月度与时段洞察。
/// 全部 `nonisolated`，可在任意线程或 Swift Testing 中直接调用。
nonisolated public enum HabitEngine {

    /// 下一个戒除里程碑天数。
    public static func abstainMilestone(after days: Int) -> Int {
        [7, 30, 100, 365, 1000].first { $0 > days } ?? max(1000, ((days / 365) + 1) * 365)
    }

    /// 戒除天数（截至指定参考日）。
    public static func abstainDays(since: Date, on referenceDate: Date = .now, calendar: Calendar = DayCalendar.calendar) -> Int {
        let start = calendar.startOfDay(for: since)
        let ref = calendar.startOfDay(for: referenceDate)
        return max(0, calendar.dateComponents([.day], from: start, to: ref).day ?? 0)
    }

    /// 单日完成度（0.0...1.0）。
    public static func fraction(
        kind: HabitKind,
        value: Double,
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> Double {
        switch kind {
        case .check:
            return value > 0 ? 1 : 0
        case .quantity(let target, _, _):
            guard target > 0 else { return 0 }
            return max(0, min(1, value / target))
        case .checklist(let steps):
            guard !steps.isEmpty else { return 0 }
            return max(0, min(1, value / Double(steps.count)))
        case .abstain(let since, _):
            let days = abstainDays(since: since, on: referenceDate, calendar: calendar)
            let target = Double(abstainMilestone(after: days))
            return target > 0 ? max(0, min(1, Double(days) / target)) : 0
        }
    }

    /// 某一天该习惯是否处于休息 / 假期状态。
    public static func isResting(
        dayKey: String,
        habitCurrentlyResting: Bool,
        todayKey: String,
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>
    ) -> Bool {
        if globalRestDayKeys.contains(dayKey) { return true }
        if habitCurrentlyResting && dayKey == todayKey { return true }
        return vacations.contains { $0.contains(dayKey: dayKey) }
    }

    /// 计算某习惯在给定周（以偏移量数组表示）的已完成次数。
    public static func completionsInWindow(
        dayOffsets: [Int],
        kind: HabitKind,
        entriesByDayKey: [String: EntryValueSnapshot],
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> Int {
        dayOffsets.reduce(0) { count, offset in
            let key = DayCalendar.dayKey(offset: offset, from: referenceDate, calendar: calendar)
            let v = entriesByDayKey[key]?.value ?? 0
            return count + (fraction(kind: kind, value: v, referenceDate: referenceDate, calendar: calendar) >= 1 ? 1 : 0)
        }
    }

    /// 计算指定日期所在自然周内的完成进度（仅对 weeklyCount 有意义）。
    public static func weeklyProgress(
        for offset: Int,
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> (done: Int, target: Int)? {
        guard case .weeklyCount(let target) = schedule else { return nil }
        let week = DayCalendar.weekOffsets(containing: offset, reference: referenceDate, calendar: calendar)
        let done = completionsInWindow(
            dayOffsets: week,
            kind: kind,
            entriesByDayKey: entriesByDayKey,
            referenceDate: referenceDate,
            calendar: calendar
        )
        return (done, max(1, target))
    }

    /// 计算指定日期所在自然月内的完成进度（仅对 monthlyCount 有意义）。
    public static func monthlyProgress(
        for offset: Int,
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> (done: Int, target: Int)? {
        guard case .monthlyCount(let target) = schedule else { return nil }
        let date = DayCalendar.date(offset: offset, from: referenceDate, calendar: calendar)
        guard let range = calendar.range(of: .day, in: .month, for: date) else { return nil }
        let ym = DayCalendar.yearMonth(of: date, calendar: calendar)
        var done = 0
        for day in range {
            let key = String(format: "%04d-%02d-%02d", ym.year, ym.month, day)
            let v = entriesByDayKey[key]?.value ?? 0
            if fraction(kind: kind, value: v, referenceDate: referenceDate, calendar: calendar) >= 1 {
                done += 1
            }
        }
        return (done, max(1, target))
    }

    /// 计算当前连胜与历史最佳连胜（支持所有 5 种执行周期与假期/休息容错）。
    public static func streaks(
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        habitCurrentlyResting: Bool = false,
        relapses: [RelapseSnapshot] = [],
        lookbackDays: Int = 450,
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> (current: Int, best: Int) {
        if case .abstain(let since, let previousBest) = kind {
            let current = abstainDays(since: since, on: referenceDate, calendar: calendar)
            let relapseBest = relapses.map(\.previousDays).max() ?? 0
            let best = max(current, previousBest, relapseBest)
            return (current, best)
        }

        let todayKey = DayCalendar.dayKey(offset: 0, from: referenceDate, calendar: calendar)

        switch schedule {
        case .weeklyCount(let target):
            return weeklyQuotaStreaks(
                target: max(1, target),
                kind: kind,
                entriesByDayKey: entriesByDayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                lookbackDays: lookbackDays,
                referenceDate: referenceDate,
                calendar: calendar
            )
        case .monthlyCount(let target):
            return monthlyQuotaStreaks(
                target: max(1, target),
                kind: kind,
                entriesByDayKey: entriesByDayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                lookbackDays: lookbackDays,
                referenceDate: referenceDate,
                calendar: calendar
            )
        case .daily, .specificWeekdays, .everyNDays:
            return dailyDueStreaks(
                kind: kind,
                schedule: schedule,
                entriesByDayKey: entriesByDayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                lookbackDays: lookbackDays,
                referenceDate: referenceDate,
                calendar: calendar
            )
        }
    }

    private static func dailyDueStreaks(
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        habitCurrentlyResting: Bool,
        todayKey: String,
        lookbackDays: Int,
        referenceDate: Date,
        calendar: Calendar
    ) -> (current: Int, best: Int) {
        var best = 0
        var running = 0

        for offset in -lookbackDays...0 {
            let date = DayCalendar.date(offset: offset, from: referenceDate, calendar: calendar)
            let key = DayCalendar.dayKey(for: date, calendar: calendar)
            let done = fraction(kind: kind, value: entriesByDayKey[key]?.value ?? 0, referenceDate: referenceDate, calendar: calendar) >= 1
            let resting = isResting(
                dayKey: key,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys
            )
            let due = schedule.isDue(on: date, calendar: calendar)

            if done {
                running += 1
                best = max(best, running)
            } else if resting || !due {
                // 假期和非计划日不中断连胜，也不凭空加分
                continue
            } else if offset == 0 {
                // 今天尚未结束：今天未完成还不算中断，保留截至昨天的连胜
                continue
            } else {
                running = 0
            }
        }

        // 从今天往回计算当前连胜
        var current = 0
        for offset in stride(from: 0, through: -lookbackDays, by: -1) {
            let date = DayCalendar.date(offset: offset, from: referenceDate, calendar: calendar)
            let key = DayCalendar.dayKey(for: date, calendar: calendar)
            let done = fraction(kind: kind, value: entriesByDayKey[key]?.value ?? 0, referenceDate: referenceDate, calendar: calendar) >= 1
            let resting = isResting(
                dayKey: key,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys
            )
            let due = schedule.isDue(on: date, calendar: calendar)

            if done {
                current += 1
            } else if resting || !due || offset == 0 {
                continue
            } else {
                break
            }
        }

        return (current, max(best, current))
    }

    /// 每周 N 次配额连胜：只要过去自然周达到每周 N 次（或整周休息），连续累计完成天数。
    private static func weeklyQuotaStreaks(
        target: Int,
        kind: HabitKind,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        habitCurrentlyResting: Bool,
        todayKey: String,
        lookbackDays: Int,
        referenceDate: Date,
        calendar: Calendar
    ) -> (current: Int, best: Int) {
        let currentWeekMonday = DayCalendar.startOfWeekOffset(for: 0, reference: referenceDate, calendar: calendar)
        let weeksCount = max(1, lookbackDays / 7)

        var weekCompletions: [(monday: Int, done: Int, isCurrent: Bool, allRest: Bool)] = []
        for w in stride(from: weeksCount, through: 0, by: -1) {
            let monday = currentWeekMonday - w * 7
            let days = (0..<7).map { monday + $0 }.filter { $0 <= 0 }
            let done = completionsInWindow(
                dayOffsets: days,
                kind: kind,
                entriesByDayKey: entriesByDayKey,
                referenceDate: referenceDate,
                calendar: calendar
            )
            let allRest = !days.isEmpty && days.allSatisfy { offset in
                let key = DayCalendar.dayKey(offset: offset, from: referenceDate, calendar: calendar)
                return isResting(
                    dayKey: key,
                    habitCurrentlyResting: habitCurrentlyResting,
                    todayKey: todayKey,
                    vacations: vacations,
                    globalRestDayKeys: globalRestDayKeys
                )
            }
            weekCompletions.append((monday, done, w == 0, allRest))
        }

        var best = 0
        var running = 0
        for wk in weekCompletions {
            if wk.done >= target {
                running += wk.done
                best = max(best, running)
            } else if wk.allRest {
                continue
            } else if wk.isCurrent {
                // 本周进行中，累计本周已完成次数
                running += wk.done
                best = max(best, running)
            } else {
                running = 0
            }
        }

        var current = 0
        for wk in weekCompletions.reversed() {
            if wk.isCurrent {
                current += wk.done
            } else if wk.done >= target {
                current += wk.done
            } else if wk.allRest {
                continue
            } else {
                break
            }
        }

        return (current, max(best, current))
    }

    /// 每月 N 次配额连胜。
    private static func monthlyQuotaStreaks(
        target: Int,
        kind: HabitKind,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        habitCurrentlyResting: Bool,
        todayKey: String,
        lookbackDays: Int,
        referenceDate: Date,
        calendar: Calendar
    ) -> (current: Int, best: Int) {
        let monthsCount = max(2, lookbackDays / 30)
        let todayStart = calendar.startOfDay(for: referenceDate)
        var monthStats: [(done: Int, isCurrent: Bool, allRest: Bool)] = []

        for m in stride(from: monthsCount, through: 0, by: -1) {
            guard let monthDate = calendar.date(byAdding: .month, value: -m, to: todayStart),
                  let range = calendar.range(of: .day, in: .month, for: monthDate) else { continue }
            let ym = DayCalendar.yearMonth(of: monthDate, calendar: calendar)
            var done = 0
            var totalValid = 0
            var restCount = 0
            for day in range {
                let key = String(format: "%04d-%02d-%02d", ym.year, ym.month, day)
                if key > todayKey { continue }
                totalValid += 1
                if fraction(kind: kind, value: entriesByDayKey[key]?.value ?? 0, referenceDate: referenceDate, calendar: calendar) >= 1 {
                    done += 1
                }
                if isResting(
                    dayKey: key,
                    habitCurrentlyResting: habitCurrentlyResting,
                    todayKey: todayKey,
                    vacations: vacations,
                    globalRestDayKeys: globalRestDayKeys
                ) {
                    restCount += 1
                }
            }
            monthStats.append((done, m == 0, totalValid > 0 && restCount == totalValid))
        }

        var best = 0
        var running = 0
        for ms in monthStats {
            if ms.done >= target {
                running += ms.done
                best = max(best, running)
            } else if ms.allRest {
                continue
            } else if ms.isCurrent {
                running += ms.done
                best = max(best, running)
            } else {
                running = 0
            }
        }

        var current = 0
        for ms in monthStats.reversed() {
            if ms.isCurrent {
                current += ms.done
            } else if ms.done >= target {
                current += ms.done
            } else if ms.allRest {
                continue
            } else {
                break
            }
        }

        return (current, max(best, current))
    }

    /// 习惯强度指数平滑曲线（近 182 天）。
    /// 假期与非计划日冻结当前强度，避免偶发休整带来挫败。
    public static func strengthSeries(
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        habitCurrentlyResting: Bool = false,
        days: Int = 182,
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> [StrengthPoint] {
        let start = -(max(14, days) - 1)
        let todayKey = DayCalendar.dayKey(offset: 0, from: referenceDate, calendar: calendar)
        var score = 0.0
        var started = false
        var points: [StrengthPoint] = []

        // 找到最早一条记录以合理初始化起点
        let firstLoggedOffset: Int? = (start...0).first { offset in
            let key = DayCalendar.dayKey(offset: offset, from: referenceDate, calendar: calendar)
            return (entriesByDayKey[key]?.value ?? 0) > 0
        }

        if let first = firstLoggedOffset, first <= start + 7 {
            score = 30.0
            started = true
        }

        for (index, offset) in (start...0).enumerated() {
            let date = DayCalendar.date(offset: offset, from: referenceDate, calendar: calendar)
            let key = DayCalendar.dayKey(for: date, calendar: calendar)
            let f: Double
            if case .abstain(let since, _) = kind {
                f = date >= calendar.startOfDay(for: since) ? 1.0 : 0.0
            } else {
                f = fraction(kind: kind, value: entriesByDayKey[key]?.value ?? 0, referenceDate: referenceDate, calendar: calendar)
            }

            if f > 0 { started = true }

            let resting = isResting(
                dayKey: key,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys
            )
            let due = schedule.isDue(on: date, calendar: calendar)

            if started {
                if resting || (!due && f == 0) {
                    // 冻结当前强度，不衰减
                } else {
                    score = score * 0.94 + (f * 100.0) * 0.06
                }
            }

            if index % 3 == 0 || offset == 0 {
                points.append(StrengthPoint(id: index, dayOffset: offset, date: date, value: score))
            }
        }
        return points
    }

    /// 最近的几段连续完成期（用于档案页「缝」—— 每段之间由金缮金线接住）。
    public static func kintsugiRuns(
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        habitCurrentlyResting: Bool = false,
        days: Int = 182,
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> [StreakRun] {
        let start = -(max(7, days) - 1)
        let todayKey = DayCalendar.dayKey(offset: 0, from: referenceDate, calendar: calendar)
        var runs: [StreakRun] = []
        var begin: Int?
        var completedInRun = 0

        for offset in start...0 {
            let date = DayCalendar.date(offset: offset, from: referenceDate, calendar: calendar)
            let key = DayCalendar.dayKey(for: date, calendar: calendar)
            let done = fraction(kind: kind, value: entriesByDayKey[key]?.value ?? 0, referenceDate: referenceDate, calendar: calendar) >= 1
            let resting = isResting(
                dayKey: key,
                habitCurrentlyResting: habitCurrentlyResting,
                todayKey: todayKey,
                vacations: vacations,
                globalRestDayKeys: globalRestDayKeys
            )
            let due = schedule.isDue(on: date, calendar: calendar)

            if done {
                if begin == nil { begin = offset }
                completedInRun += 1
            } else if resting || !due {
                // 保持当前段不中断
                continue
            } else {
                if let b = begin, completedInRun >= 2 {
                    runs.append(StreakRun(start: b, end: offset - 1))
                }
                begin = nil
                completedInRun = 0
            }
        }
        if let b = begin, completedInRun >= 1 {
            runs.append(StreakRun(start: b, end: 0))
        }
        return Array(runs.suffix(5).reversed())
    }

    /// 近 N 个月度完成率（默认 6 个月，适合 Swift Charts 柱状图）。
    public static func monthlyRates(
        kind: HabitKind,
        schedule: HabitSchedule,
        entriesByDayKey: [String: EntryValueSnapshot],
        vacations: [VacationSnapshot],
        globalRestDayKeys: Set<String>,
        months: Int = 6,
        referenceDate: Date = .now,
        calendar: Calendar = DayCalendar.calendar
    ) -> [MonthlyRatePoint] {
        let todayStart = calendar.startOfDay(for: referenceDate)
        let todayKey = DayCalendar.dayKey(for: todayStart, calendar: calendar)
        var result: [MonthlyRatePoint] = []

        for m in stride(from: max(1, months) - 1, through: 0, by: -1) {
            guard let monthDate = calendar.date(byAdding: .month, value: -m, to: todayStart),
                  let range = calendar.range(of: .day, in: .month, for: monthDate) else { continue }
            let ym = DayCalendar.yearMonth(of: monthDate, calendar: calendar)
            var dueDays = 0
            var completedDays = 0

            for day in range {
                let key = String(format: "%04d-%02d-%02d", ym.year, ym.month, day)
                if key > todayKey { continue }
                guard let date = DayCalendar.date(fromDayKey: key, calendar: calendar) else { continue }
                let resting = isResting(
                    dayKey: key,
                    habitCurrentlyResting: false,
                    todayKey: todayKey,
                    vacations: vacations,
                    globalRestDayKeys: globalRestDayKeys
                )
                if resting { continue }
                let done = fraction(kind: kind, value: entriesByDayKey[key]?.value ?? 0, referenceDate: referenceDate, calendar: calendar) >= 1

                if case .abstain(let since, _) = kind {
                    dueDays += 1
                    if date >= calendar.startOfDay(for: since) { completedDays += 1 }
                } else if schedule.isDue(on: date, calendar: calendar) {
                    dueDays += 1
                    if done { completedDays += 1 }
                } else if done {
                    completedDays += 1
                }
            }

            let denominator: Double
            switch schedule {
            case .weeklyCount(let n):
                denominator = max(1, Double(dueDays) / 7.0 * Double(n))
            case .monthlyCount(let n):
                denominator = Double(max(1, n))
            default:
                denominator = Double(max(1, dueDays))
            }
            let rate = dueDays == 0 ? 0 : min(100, (Double(completedDays) / denominator) * 100.0)
            result.append(MonthlyRatePoint(
                id: "\(ym.year)-\(ym.month)",
                year: ym.year,
                month: ym.month,
                label: "\(ym.month)月",
                rate: rate,
                completedDays: completedDays,
                dueDays: dueDays
            ))
        }
        return result
    }

    /// 时段规律点阵（取近 90 天有完成时间戳的记录）+ 一句话洞察文案。
    public static func timeOfDayInsights(
        entriesByDayKey: [String: EntryValueSnapshot],
        calendar: Calendar = DayCalendar.calendar
    ) -> (points: [TimeOfDayPoint], summary: String?) {
        let sorted = entriesByDayKey.values
            .compactMap { entry -> (dayKey: String, date: Date)? in
                guard entry.value > 0, let completedAt = entry.completedAt else { return nil }
                return (entry.dayKey, completedAt)
            }
            .sorted { $0.dayKey < $1.dayKey }
            .suffix(60)

        var points: [TimeOfDayPoint] = []
        var sinSum = 0.0
        var cosSum = 0.0

        for (index, item) in sorted.enumerated() {
            let comps = calendar.dateComponents([.hour, .minute], from: item.date)
            let hour = Double(comps.hour ?? 9) + Double(comps.minute ?? 0) / 60.0
            let weekday = DayCalendar.isoWeekday(item.date, calendar: calendar)
            points.append(TimeOfDayPoint(id: index, hour: hour, weekday: weekday, dayKey: item.dayKey))

            let angle = (hour / 24.0) * 2.0 * .pi
            sinSum += sin(angle)
            cosSum += cos(angle)
        }

        guard points.count >= 3 else { return (points, nil) }

        // 使用圆周均值，妥善处理跨午夜（例如 23:30 与 00:15）
        var meanAngle = atan2(sinSum / Double(points.count), cosSum / Double(points.count))
        if meanAngle < 0 { meanAngle += 2.0 * .pi }
        let meanHour = (meanAngle / (2.0 * .pi)) * 24.0
        let hh = Int(meanHour) % 24
        let mm = (Int((meanHour - Double(hh)) * 60) / 15) * 15
        let timeStr = String(format: "%02d:%02d", hh, mm)

        let phase: String
        switch hh {
        case 5..<9: phase = "清晨"
        case 9..<12: phase = "上午"
        case 12..<14: phase = "午间"
        case 14..<18: phase = "午后"
        case 18..<22: phase = "傍晚"
        default: phase = "夜里"
        }
        return (points, "多在\(phase) \(timeStr) 左右完成")
    }

    /// 温和的默认通知文案（严格遵循设计指南第十一章：无 emoji，无感叹号，不催促）。
    public static func gentleDefaultReminder(name: String, symbol: String, kind: HabitKind) -> String {
        let lower = name.lowercased()
        if lower.contains("冥想") || lower.contains("呼吸") || symbol == "wind" {
            return "花几分钟，和自己待一会儿。"
        }
        if lower.contains("水") || symbol == "drop" {
            return "喝口水吧。"
        }
        if lower.contains("读") || lower.contains("书") || symbol == "book.closed" {
            return "书还在原来那一页等你。"
        }
        if lower.contains("日记") || lower.contains("写") || symbol == "pencil.line" {
            return "给今天留几行字。"
        }
        if lower.contains("跑") || lower.contains("伸展") || lower.contains("运动") || symbol.hasPrefix("figure.") {
            return "动一动，身体会记得。"
        }
        if lower.contains("睡") || symbol == "moon.stars" {
            return "慢下来，准备休息了。"
        }
        if case .abstain(let since, _) = kind {
            let days = abstainDays(since: since)
            return days > 0 ? "已经 \(days) 天了。" : "安静地走好今天。"
        }
        return "轮到「\(name)」了，慢慢来。"
    }
}
