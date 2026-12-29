import Foundation
import SwiftData

/// 确定性的 400 天示例数据生成器。
/// 用于视觉快照回归（SnapshotHarness）、Xcode Preview 以及首次体验时的「载入示例习惯」。
public enum SampleDataSeeder {
    public static let historyDepth = 400
    public static let repairedDayOffsets: Set<Int> = [-3, -17, -40, -88, -151]
    public static let restDayRange: ClosedRange<Int> = -130 ... -124

    public static func seed(into context: ModelContext, referenceDate: Date = .now) {
        let cal = DayCalendar.calendar
        let startDate = DayCalendar.date(offset: -historyDepth, from: referenceDate, calendar: cal)

        let specs: [(
            name: String, symbol: String, mineral: MineralID, kind: HabitKind,
            period: HabitPeriod, schedule: HabitSchedule, noteLabel: String,
            isResting: Bool, typicalHour: Int, reminderHour: Int
        )] = [
            ("冥想", "wind", .celadon, .check, .morning, .daily, "10 分钟", false, 7, 7),
            ("晨间伸展", "figure.flexibility", .ochre, .checklist(steps: ["颈部", "肩背", "髋部", "小腿"]),
             .morning, .daily, "", false, 8, 8),
            ("喝水", "drop", .glacier, .quantity(target: 2000, step: 250, unit: "ml"),
             .allDay, .daily, "", false, 15, 14),
            ("不喝含糖饮料", "cup.and.saucer", .sandalwood,
             .abstain(since: DayCalendar.date(offset: -23, from: referenceDate, calendar: cal), previousBest: 41),
             .allDay, .daily, "", false, 12, 12),
            ("阅读", "book.closed", .indigoMist, .quantity(target: 30, step: 5, unit: "页"),
             .evening, .daily, "", false, 21, 21),
            ("写日记", "pencil.line", .wisteria, .check, .evening, .daily, "", false, 22, 22),
            ("跑步", "figure.run", .moss, .check, .evening, .weeklyCount(3), "", true, 19, 18)
        ]

        var records: [HabitRecord] = []
        for (idx, s) in specs.enumerated() {
            let record = HabitRecord(
                name: s.name,
                symbol: s.symbol,
                mineralID: s.mineral,
                kind: s.kind,
                period: s.period,
                schedule: s.schedule,
                noteLabel: s.noteLabel,
                sortOrder: idx,
                isResting: s.isResting,
                createdAt: startDate,
                reminder: ReminderConfig(
                    enabled: idx == 0 || idx == 4,
                    hour: s.reminderHour,
                    minute: 30,
                    message: HabitEngine.gentleDefaultReminder(name: s.name, symbol: s.symbol, kind: s.kind)
                )
            )
            context.insert(record)
            records.append(record)
        }

        // 历史打卡日志（越接近今天越稳定，形成渐入佳境的墙）
        var rng = CoreSeededRandom(seed: 29)
        for offset in -historyDepth ... -1 {
            let date = DayCalendar.date(offset: offset, from: referenceDate, calendar: cal)
            let key = DayCalendar.dayKey(for: date, calendar: cal)
            if restDayRange.contains(offset) {
                let note = DayNote(dayKey: key, text: "", isGlobalRest: true)
                context.insert(note)
                continue
            }
            let maturity = 0.55 + 0.35 * (1.0 - Double(-offset) / Double(historyDepth))
            let repaired = repairedDayOffsets.contains(offset)

            for (i, record) in records.enumerated() {
                let spec = specs[i]
                if case .abstain = spec.kind { continue }
                // 为最近几天的示例制造稳定的连续天数，呈现真实养成感
                let guaranteedStreakDays: Int = switch spec.name {
                case "冥想": 11
                case "晨间伸展": 4
                case "喝水": 31
                case "阅读": 7
                case "写日记": 19
                default: 0
                }
                let r = rng.unit()
                let forceComplete = guaranteedStreakDays > 0 && offset >= -guaranteedStreakDays
                let bias = maturity - Double(i % 3) * 0.05
                let val: Double
                var mask = 0
                switch spec.kind {
                case .check:
                    val = (forceComplete || r < bias) ? 1 : 0
                case .quantity(let target, let step, _):
                    val = (forceComplete || r < bias) ? target : (r < bias + 0.2 ? (target * rng.unit() / step).rounded() * step : 0)
                case .checklist(let steps):
                    val = (forceComplete || r < bias) ? Double(steps.count) : Double(Int(rng.unit() * Double(steps.count)))
                    let doneCount = Int(val)
                    for bit in 0..<doneCount { mask |= (1 << bit) }
                case .abstain:
                    val = 0
                }

                if val > 0 {
                    let jitterMin = Int((rng.unit() - 0.5) * 90)
                    let baseTime = cal.date(bySettingHour: spec.typicalHour, minute: 20, second: 0, of: date) ?? date
                    let completedAt = cal.date(byAdding: .minute, value: jitterMin, to: baseTime) ?? baseTime
                    let entry = HabitEntry(
                        dayKey: key,
                        value: val,
                        completedStepsMask: mask,
                        isRepaired: repaired,
                        completedAt: completedAt,
                        updatedAt: completedAt,
                        habit: record
                    )
                    context.insert(entry)
                }
            }
        }

        // 今日状态（保留呼吸感：已完成 1 项，进行中 2 项，待完成 2 项）
        let todayKey = DayCalendar.dayKey(offset: 0, from: referenceDate, calendar: cal)
        let todayValues: [String: (Double, Int)] = [
            "冥想": (1, 0),
            "晨间伸展": (2, 0b0011),
            "喝水": (1250, 0)
        ]
        for (i, record) in records.enumerated() {
            if let (val, mask) = todayValues[record.name] {
                let completedAt = cal.date(bySettingHour: specs[i].typicalHour, minute: 15, second: 0, of: referenceDate)
                let entry = HabitEntry(
                    dayKey: todayKey,
                    value: val,
                    completedStepsMask: mask,
                    isRepaired: false,
                    completedAt: completedAt,
                    updatedAt: referenceDate,
                    habit: record
                )
                context.insert(entry)
            }
        }

        // 为「不喝含糖饮料」添加一条温和的过往金缮复盘
        if let abstainRecord = records.first(where: { $0.kind.isAbstain }) {
            let relapseDate = DayCalendar.date(offset: -24, from: referenceDate, calendar: cal)
            let relapse = AbstainRelapse(
                occurredAt: relapseDate,
                previousDays: 41,
                reflection: "和老朋友吃晚饭时喝了半杯冰红茶。没有自责，明天继续。",
                habit: abstainRecord
            )
            context.insert(relapse)
        }

        // 为「跑步」记录一段进行中的休息假期
        if let runRecord = records.first(where: { $0.name == "跑步" }) {
            let vac = HabitVacation(
                startDayKey: DayCalendar.dayKey(offset: -2, from: referenceDate, calendar: cal),
                endDayKey: nil,
                reason: "膝盖微酸，休养几天",
                habit: runRecord
            )
            context.insert(vac)
        }

        // 专注会话示例
        if let meditate = records.first(where: { $0.name == "冥想" }) {
            for d in [-6, -4, -2, -1, 0] {
                let dt = DayCalendar.date(offset: d, from: referenceDate, calendar: cal)
                let session = FocusSession(
                    dayKey: DayCalendar.dayKey(for: dt, calendar: cal),
                    startedAt: cal.date(bySettingHour: 7, minute: 15, second: 0, of: dt) ?? dt,
                    durationSeconds: 10 * 60,
                    mode: .countdown,
                    habit: meditate
                )
                context.insert(session)
            }
        }

        // 一页安静的日记
        let noteDayKey = DayCalendar.dayKey(offset: -2, from: referenceDate, calendar: cal)
        let note = DayNote(
            dayKey: noteDayKey,
            text: "下了一整天的雨。读完了《海边的卡夫卡》最后三章，泡了一壶白茶。",
            isGlobalRest: false
        )
        context.insert(note)

        try? context.save()
    }
}
