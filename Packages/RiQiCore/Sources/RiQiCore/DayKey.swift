import Foundation

/// 规范化的本地日历日期与 DayKey 工具。
///
/// 使用 `"yyyy-MM-dd"` 作为跨时区、跨夏令时零漂移的日历键。周一为一周第一天。
nonisolated public enum DayCalendar {
    public static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "zh_CN")
        c.firstWeekday = 2
        c.timeZone = .autoupdatingCurrent
        return c
    }

    public static let monthNames = [
        "一月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "十一月", "十二月"
    ]

    private static let weekdayShortNames = ["日", "一", "二", "三", "四", "五", "六"]

    public static func startOfDay(_ date: Date = .now, calendar: Calendar = Self.calendar) -> Date {
        calendar.startOfDay(for: date)
    }

    public static func date(offset: Int, from reference: Date = .now, calendar: Calendar = Self.calendar) -> Date {
        let base = calendar.startOfDay(for: reference)
        return calendar.date(byAdding: .day, value: offset, to: base) ?? base
    }

    public static func offset(of date: Date, from reference: Date = .now, calendar: Calendar = Self.calendar) -> Int {
        let base = calendar.startOfDay(for: reference)
        let target = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: base, to: target).day ?? 0
    }

    public static func dayKey(for date: Date, calendar: Calendar = Self.calendar) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    public static func dayKey(offset: Int, from reference: Date = .now, calendar: Calendar = Self.calendar) -> String {
        dayKey(for: date(offset: offset, from: reference, calendar: calendar), calendar: calendar)
    }

    public static func date(fromDayKey key: String, calendar: Calendar = Self.calendar) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]) else { return nil }
        var comps = DateComponents()
        comps.calendar = calendar
        comps.timeZone = calendar.timeZone
        comps.year = y
        comps.month = m
        comps.day = d
        return calendar.date(from: comps)
    }

    public static func offset(ofDayKey key: String, from reference: Date = .now, calendar: Calendar = Self.calendar) -> Int? {
        guard let target = date(fromDayKey: key, calendar: calendar) else { return nil }
        return offset(of: target, from: reference, calendar: calendar)
    }

    /// 0 = 周一 … 6 = 周日
    public static func mondayIndex(_ date: Date, calendar: Calendar = Self.calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    /// 1 = 周一 … 7 = 周日（用于指定星期规则）
    public static func isoWeekday(_ date: Date, calendar: Calendar = Self.calendar) -> Int {
        mondayIndex(date, calendar: calendar) + 1
    }

    public static func weekdayShort(_ date: Date, calendar: Calendar = Self.calendar) -> String {
        weekdayShortNames[calendar.component(.weekday, from: date) - 1]
    }

    public static func weekdayShort(isoWeekday: Int) -> String {
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        guard isoWeekday >= 1 && isoWeekday <= 7 else { return "" }
        return names[isoWeekday - 1]
    }

    public static func weekday(_ date: Date, calendar: Calendar = Self.calendar) -> String {
        "星期" + weekdayShort(date, calendar: calendar)
    }

    public static func monthDay(_ date: Date, calendar: Calendar = Self.calendar) -> String {
        "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    public static func yearMonthDay(_ date: Date, calendar: Calendar = Self.calendar) -> String {
        "\(calendar.component(.year, from: date))年\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
    }

    public static func dotted(_ date: Date, calendar: Calendar = Self.calendar) -> String {
        String(format: "%02d.%02d", calendar.component(.month, from: date), calendar.component(.day, from: date))
    }

    /// 返回包含某个日期偏移的周一到周日 7 个偏移量。
    public static func weekOffsets(containing offset: Int = 0, reference: Date = .now, calendar: Calendar = Self.calendar) -> [Int] {
        let target = date(offset: offset, from: reference, calendar: calendar)
        let idx = mondayIndex(target, calendar: calendar)
        let monday = offset - idx
        return (0..<7).map { monday + $0 }
    }

    /// 返回指定日期所在自然周的周一偏移（相对于 reference）。
    public static func startOfWeekOffset(for offset: Int, reference: Date = .now, calendar: Calendar = Self.calendar) -> Int {
        let target = date(offset: offset, from: reference, calendar: calendar)
        return offset - mondayIndex(target, calendar: calendar)
    }

    /// 返回 (year, month) 元组。
    public static func yearMonth(of date: Date, calendar: Calendar = Self.calendar) -> (year: Int, month: Int) {
        (calendar.component(.year, from: date), calendar.component(.month, from: date))
    }

    public static func number(_ v: Double) -> String {
        if v.rounded() == v {
            return v.formatted(.number.precision(.fractionLength(0)))
        }
        return v.formatted(.number.precision(.fractionLength(0...1)))
    }

    public static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

/// 可复现的伪随机数（无 UIKit 依赖）。
nonisolated public struct CoreSeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    public mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}
