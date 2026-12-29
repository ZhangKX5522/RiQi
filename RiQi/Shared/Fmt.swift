import Foundation
import RiQiCore

/// 日期与数字格式（委派给 RiQiCore.DayCalendar，周一为一周第一天）。
nonisolated enum Fmt {
    static var calendar: Calendar { DayCalendar.calendar }
    static var monthNames: [String] { DayCalendar.monthNames }
    static var today: Date { DayCalendar.startOfDay(.now) }

    static func date(offset: Int, from reference: Date = .now) -> Date {
        DayCalendar.date(offset: offset, from: reference)
    }

    static func offset(of date: Date, from reference: Date = .now) -> Int {
        DayCalendar.offset(of: date, from: reference)
    }

    static func monthDay(_ d: Date) -> String { DayCalendar.monthDay(d) }
    static func yearMonthDay(_ d: Date) -> String { DayCalendar.yearMonthDay(d) }
    static func dotted(_ d: Date) -> String { DayCalendar.dotted(d) }
    static func weekdayShort(_ d: Date) -> String { DayCalendar.weekdayShort(d) }
    static func weekday(_ d: Date) -> String { DayCalendar.weekday(d) }
    static func mondayIndex(_ d: Date) -> Int { DayCalendar.mondayIndex(d) }
    static func number(_ v: Double) -> String { DayCalendar.number(v) }
    static func clock(_ seconds: TimeInterval) -> String { DayCalendar.clock(seconds) }
}
