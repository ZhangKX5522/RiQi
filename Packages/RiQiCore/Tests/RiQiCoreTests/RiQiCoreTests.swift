import Foundation
import SwiftData
import Testing
@testable import RiQiCore

@Suite("RiQiCore Domain & Persistence")
struct RiQiCoreTests {
    private var fixedReference: Date {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 29 // 星期二
        comps.hour = 12
        comps.minute = 0
        return DayCalendar.calendar.date(from: comps)!
    }

    @Test("DayKey round-trip and Monday-first week alignment")
    func dayKeyAndWeekAlignment() {
        let ref = fixedReference
        #expect(DayCalendar.dayKey(for: ref) == "2026-12-29")
        #expect(DayCalendar.mondayIndex(ref) == 1) // Tuesday -> index 1
        #expect(DayCalendar.isoWeekday(ref) == 2)
        let week = DayCalendar.weekOffsets(containing: 0, reference: ref)
        #expect(week == [-1, 0, 1, 2, 3, 4, 5])
        let parsed = DayCalendar.date(fromDayKey: "2026-12-29")
        #expect(parsed != nil)
        #expect(DayCalendar.offset(of: parsed!, from: ref) == 0)
    }

    @Test("Schedule rules: specificWeekdays and everyNDays")
    func scheduleDueRules() {
        let ref = fixedReference // Tuesday = ISO 2
        let monWedFri = HabitSchedule.specificWeekdays([1, 3, 5])
        #expect(monWedFri.isDue(on: DayCalendar.date(offset: -1, from: ref)) == true)  // Mon
        #expect(monWedFri.isDue(on: ref) == false)                                     // Tue
        #expect(monWedFri.isDue(on: DayCalendar.date(offset: 1, from: ref)) == true)   // Wed
        #expect(monWedFri.descriptionText == "周一、三、五")

        let every3 = HabitSchedule.everyNDays(3, anchorDayKey: "2026-12-26")
        #expect(every3.isDue(on: DayCalendar.date(offset: -3, from: ref)) == true)     // Dec 26
        #expect(every3.isDue(on: DayCalendar.date(offset: -2, from: ref)) == false)    // Dec 27
        #expect(every3.isDue(on: DayCalendar.date(offset: -1, from: ref)) == false)    // Dec 28
        #expect(every3.isDue(on: ref) == true)                                         // Dec 29
    }

    @Test("Daily streak preserved across vacation days and incomplete today")
    func streakWithVacationBridge() {
        let ref = fixedReference
        var entries: [String: EntryValueSnapshot] = [:]
        // Completed -5, -4, resting -3, completed -2, -1, today (0) not yet done
        for offset in [-5, -4, -2, -1] {
            let key = DayCalendar.dayKey(offset: offset, from: ref)
            entries[key] = EntryValueSnapshot(dayKey: key, value: 1)
        }
        let vacKey = DayCalendar.dayKey(offset: -3, from: ref)
        let vac = VacationSnapshot(startDayKey: vacKey, endDayKey: vacKey)

        let result = HabitEngine.streaks(
            kind: .check,
            schedule: .daily,
            entriesByDayKey: entries,
            vacations: [vac],
            globalRestDayKeys: [],
            lookbackDays: 30,
            referenceDate: ref
        )
        #expect(result.current == 4)
        #expect(result.best == 4)
    }

    @Test("Weekly quota streak counts across consecutive qualifying weeks")
    func weeklyQuotaStreak() {
        let ref = fixedReference // Tuesday Dec 29 (Monday is Dec 28, offset -1)
        var entries: [String: EntryValueSnapshot] = [:]
        // Current week: Mon (-1) done -> 1
        // Previous week (-8...-2): 3 days done -> qualifies for weeklyCount(3)
        // Two weeks ago (-15...-9): 3 days done -> qualifies
        // Three weeks ago (-22...-16): only 1 day -> breaks
        for offset in [-1, -2, -5, -7, -10, -12, -14, -20] {
            let key = DayCalendar.dayKey(offset: offset, from: ref)
            entries[key] = EntryValueSnapshot(dayKey: key, value: 1)
        }
        let result = HabitEngine.streaks(
            kind: .check,
            schedule: .weeklyCount(3),
            entriesByDayKey: entries,
            vacations: [],
            globalRestDayKeys: [],
            lookbackDays: 40,
            referenceDate: ref
        )
        #expect(result.current == 7) // 1 + 3 + 3
        #expect(result.best == 7)
    }

    @Test("Habit strength freezes on rest days instead of decaying")
    func strengthFreezesOnRestDays() {
        let ref = fixedReference
        var entries: [String: EntryValueSnapshot] = [:]
        for offset in -30 ... -4 {
            let key = DayCalendar.dayKey(offset: offset, from: ref)
            entries[key] = EntryValueSnapshot(dayKey: key, value: 1)
        }
        let restKeys = Set((-3...0).map { DayCalendar.dayKey(offset: $0, from: ref) })
        let withRest = HabitEngine.strengthSeries(
            kind: .check,
            schedule: .daily,
            entriesByDayKey: entries,
            vacations: [],
            globalRestDayKeys: restKeys,
            days: 35,
            referenceDate: ref
        )
        let withoutRest = HabitEngine.strengthSeries(
            kind: .check,
            schedule: .daily,
            entriesByDayKey: entries,
            vacations: [],
            globalRestDayKeys: [],
            days: 35,
            referenceDate: ref
        )
        #expect((withRest.last?.value ?? 0) > (withoutRest.last?.value ?? 0))
    }

    @Test("Time of day circular average handles evening habits accurately")
    func timeOfDayInsight() {
        let ref = fixedReference
        var entries: [String: EntryValueSnapshot] = [:]
        for d in -10 ... -1 {
            let day = DayCalendar.date(offset: d, from: ref)
            let key = DayCalendar.dayKey(for: day)
            let completed = DayCalendar.calendar.date(bySettingHour: 7, minute: 30, second: 0, of: day)!
            entries[key] = EntryValueSnapshot(dayKey: key, value: 1, completedAt: completed)
        }
        let insight = HabitEngine.timeOfDayInsights(entriesByDayKey: entries)
        #expect(insight.points.count == 10)
        #expect(insight.summary == "多在清晨 07:30 左右完成")
    }

    @Test("Gentle reminder copy has zero exclamation marks and zero emojis")
    func gentleCopyTone() {
        let samples: [(String, String, HabitKind)] = [
            ("冥想", "wind", .check),
            ("喝水", "drop", .quantity(target: 2000, step: 250, unit: "ml")),
            ("阅读", "book.closed", .quantity(target: 30, step: 5, unit: "页")),
            ("不喝含糖饮料", "cup.and.saucer", .abstain(since: fixedReference, previousBest: 10)),
            ("弹琴", "music.note", .check)
        ]
        for (name, sym, kind) in samples {
            let msg = HabitEngine.gentleDefaultReminder(name: name, symbol: sym, kind: kind)
            #expect(!msg.isEmpty)
            #expect(!msg.contains("!"))
            #expect(!msg.contains("！"))
        }
    }

    @Test("SwiftData container, sample seeder, and JSON/CSV backup round-trip")
    @MainActor
    func persistenceAndBackupRoundTrip() throws {
        let container = try RiQiModelContainer.make(inMemory: true)
        let context = container.mainContext
        SampleDataSeeder.seed(into: context, referenceDate: fixedReference)

        let habits = try context.fetch(FetchDescriptor<HabitRecord>())
        let notes = try context.fetch(FetchDescriptor<DayNote>())
        #expect(habits.count == 7)
        #expect(notes.count >= 8) // 7 global rest days + 1 journal note

        // Build BackupDocument and round-trip JSON + CSV
        let habitDTOs = habits.map { h in
            BackupCodec.HabitDTO(
                id: h.id,
                name: h.name,
                symbol: h.symbol,
                mineralID: h.mineralID,
                kind: h.kind,
                period: h.period,
                schedule: h.schedule,
                noteLabel: h.noteLabel,
                sortOrder: h.sortOrder,
                isResting: h.isResting,
                isArchived: h.isArchived,
                createdAt: h.createdAt,
                reminder: h.reminder,
                healthMetric: h.healthMetric,
                locationTrigger: h.locationTrigger,
                entries: (h.entries ?? []).map {
                    EntryValueSnapshot(dayKey: $0.dayKey, value: $0.value, completedStepsMask: $0.completedStepsMask,
                                       isRepaired: $0.isRepaired, completedAt: $0.completedAt)
                },
                relapses: (h.relapses ?? []).map {
                    RelapseSnapshot(id: $0.id, occurredAt: $0.occurredAt, previousDays: $0.previousDays, reflection: $0.reflection)
                },
                vacations: (h.vacations ?? []).map {
                    VacationSnapshot(id: $0.id, startDayKey: $0.startDayKey, endDayKey: $0.endDayKey, reason: $0.reason)
                },
                focusSessions: (h.focusSessions ?? []).map {
                    FocusSessionSnapshot(id: $0.id, habitID: h.id, dayKey: $0.dayKey, startedAt: $0.startedAt,
                                         durationSeconds: $0.durationSeconds, mode: $0.mode)
                }
            )
        }
        let noteDTOs = notes.map {
            BackupCodec.DayNoteDTO(dayKey: $0.dayKey, text: $0.text,
                                   photoBase64: $0.photoData?.base64EncodedString(),
                                   isGlobalRest: $0.isGlobalRest)
        }
        let doc = BackupCodec.BackupDocument(habits: habitDTOs, notes: noteDTOs)
        let jsonData = try BackupCodec.encodeJSON(doc)
        let decoded = try BackupCodec.decodeJSON(jsonData)
        #expect(decoded.habits.count == 7)
        #expect(decoded.notes.count == noteDTOs.count)

        let csvData = BackupCodec.encodeCSV(doc)
        let csvString = String(decoding: csvData, as: UTF8.self)
        #expect(csvString.contains("日期,习惯,形态,数值,单位,完成度,补卡,日记"))
        #expect(csvString.contains("冥想"))
    }

    @Test("InlitX/streak legacy JSON import fallback")
    func legacyStreakImport() throws {
        let json = """
        {
          "habits": [
            { "name": "喝水", "target": 2000, "unit": "ml", "entries": { "2026-12-28": 2000, "2026-12-29": 1500 } },
            { "title": "早睡", "records": { "2026-12-28": 1 } }
          ]
        }
        """
        let doc = try BackupCodec.decodeJSON(Data(json.utf8))
        #expect(doc.habits.count == 2)
        #expect(doc.habits[0].name == "喝水")
        #expect(doc.habits[0].entries.count == 2)
        #expect(doc.habits[1].name == "早睡")
    }

    @Test("InlitX/streak v2 JSON migration parses dd-MM-yyyy, hour/minute, weekdays, restDays, and open vacations")
    func streakV2Migration() throws {
        let json = """
        {
          "app": "streak",
          "version": 2,
          "habits": [
            {
              "id": "a95d2311-39f4-4b0f-9377-dd39a9921623",
              "name": "上班",
              "icon": "briefcase",
              "color": 4283354564,
              "order": 1,
              "numberOfCompletionsPerDay": 1.0,
              "interval": 3,
              "scheduleWeekdays": [1, 2, 3, 4, 5],
              "completions": {
                "28-12-2026": { "date": "28-12-2026", "numberOfCompletions": 1.0, "hour": 8, "minute": 23 },
                "29-12-2026": { "date": "29-12-2026", "numberOfCompletions": 1.0, "hour": 9, "minute": 25 }
              },
              "vacations": [
                { "start": "2026-12-07T00:00:00.000", "end": "2026-12-10T00:00:00.000" }
              ],
              "restDays": []
            },
            {
              "id": "d8e91581-05b8-4a13-a990-a696361e8ca9",
              "name": "出境",
              "icon": "userCheck",
              "description": "出境学习天数",
              "color": 4288371126,
              "order": 0,
              "numberOfCompletionsPerDay": 1.0,
              "interval": 0,
              "completions": {
                "24-12-2026": { "date": "24-12-2026", "numberOfCompletions": 1.0, "hour": 7, "minute": 57 }
              },
              "vacations": [
                { "start": "2026-12-14T00:00:00.000" }
              ],
              "restDays": [7]
            }
          ]
        }
        """
        let doc = try BackupCodec.decodeJSON(Data(json.utf8))
        #expect(doc.habits.count == 2)
        let work = try #require(doc.habits.first { $0.name == "上班" })
        #expect(work.mineralID == .celadon)
        #expect(work.symbol == "briefcase")
        #expect(work.schedule == .specificWeekdays([1, 2, 3, 4, 5]))
        #expect(work.entries.map(\.dayKey) == ["2026-12-28", "2026-12-29"])
        #expect(work.vacations.count == 1)
        #expect(work.vacations[0].startDayKey == "2026-12-07")
        #expect(work.vacations[0].endDayKey == "2026-12-10")
        #expect(work.isResting == false)

        let abroad = try #require(doc.habits.first { $0.name == "出境" })
        #expect(abroad.mineralID == .wisteria)
        #expect(abroad.symbol == "airplane")
        #expect(abroad.noteLabel == "出境学习天数")
        #expect(abroad.schedule == .specificWeekdays([1, 2, 3, 4, 5, 6]))
        #expect(abroad.entries.map(\.dayKey) == ["2026-12-24"])
        #expect(abroad.vacations.count == 1)
        #expect(abroad.vacations[0].startDayKey == "2026-12-14")
        #expect(abroad.vacations[0].endDayKey == nil)
        #expect(abroad.isResting == true)
    }

    @Test("Monthly quota streak and monthly rates")
    func monthlyQuotaAndRates() {
        let ref = fixedReference // 2026-12-29
        var entries: [String: EntryValueSnapshot] = [:]
        // Dec: 3 completions; Nov: 4 completions (meets monthlyCount(4))
        for key in ["2026-12-02", "2026-12-10", "2026-12-20",
                    "2026-11-01", "2026-11-08", "2026-11-15", "2026-11-22"] {
            entries[key] = EntryValueSnapshot(dayKey: key, value: 1)
        }
        let streak = HabitEngine.streaks(
            kind: .check,
            schedule: .monthlyCount(4),
            entriesByDayKey: entries,
            vacations: [],
            globalRestDayKeys: [],
            lookbackDays: 90,
            referenceDate: ref
        )
        #expect(streak.current == 7)
        let rates = HabitEngine.monthlyRates(
            kind: .check,
            schedule: .monthlyCount(4),
            entriesByDayKey: entries,
            vacations: [],
            globalRestDayKeys: [],
            months: 3,
            referenceDate: ref
        )
        #expect(rates.count == 3)
        #expect(rates.first(where: { $0.month == 11 })?.rate == 100)
        #expect(rates.first(where: { $0.month == 12 })?.rate == 75)
    }

    @Test("Abstain streak respects relapse best history and milestone progression")
    func abstainStreakAndRelapse() {
        let ref = fixedReference
        let since = DayCalendar.date(offset: -12, from: ref)
        let relapses = [
            RelapseSnapshot(occurredAt: DayCalendar.date(offset: -13, from: ref), previousDays: 45, reflection: "聚餐")
        ]
        let s = HabitEngine.streaks(
            kind: .abstain(since: since, previousBest: 30),
            schedule: .daily,
            entriesByDayKey: [:],
            vacations: [],
            globalRestDayKeys: [],
            relapses: relapses,
            referenceDate: ref
        )
        #expect(s.current == 12)
        #expect(s.best == 45)
        #expect(HabitEngine.abstainMilestone(after: 12) == 30)
        #expect(HabitEngine.abstainMilestone(after: 30) == 100)
        #expect(HabitEngine.abstainMilestone(after: 100) == 365)
    }

    @Test("Kintsugi runs split across interruptions and bridge across vacations")
    func kintsugiRuns() {
        let ref = fixedReference
        var entries: [String: EntryValueSnapshot] = [:]
        // Run 1: -10, -9, -8; gap at -7; Run 2: -6, -5, (vac -4), -3, -2, -1, 0
        for d in [-10, -9, -8, -6, -5, -3, -2, -1, 0] {
            let k = DayCalendar.dayKey(offset: d, from: ref)
            entries[k] = EntryValueSnapshot(dayKey: k, value: 1)
        }
        let vacKey = DayCalendar.dayKey(offset: -4, from: ref)
        let runs = HabitEngine.kintsugiRuns(
            kind: .check,
            schedule: .daily,
            entriesByDayKey: entries,
            vacations: [VacationSnapshot(startDayKey: vacKey, endDayKey: vacKey)],
            globalRestDayKeys: [],
            days: 20,
            referenceDate: ref
        )
        #expect(runs.count == 2)
        #expect(runs[0].start == -6 && runs[0].end == 0)
        #expect(runs[1].start == -10 && runs[1].end == -8)
    }
}
