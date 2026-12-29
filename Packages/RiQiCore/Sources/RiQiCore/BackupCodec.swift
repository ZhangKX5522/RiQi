import Foundation

/// 数据自由：无损 JSON v1 备份导出/导入、可读 CSV 导出，以及 InlitX/streak 迁移导入。
nonisolated public enum BackupCodec {
    public static let currentSchemaVersion = 1

    public struct BackupDocument: Codable, Sendable {
        public var schemaVersion: Int
        public var exportedAt: Date
        public var appName: String
        public var habits: [HabitDTO]
        public var notes: [DayNoteDTO]

        public init(
            schemaVersion: Int = BackupCodec.currentSchemaVersion,
            exportedAt: Date = .now,
            appName: String = "日砌 · Tessera",
            habits: [HabitDTO],
            notes: [DayNoteDTO]
        ) {
            self.schemaVersion = schemaVersion
            self.exportedAt = exportedAt
            self.appName = appName
            self.habits = habits
            self.notes = notes
        }
    }

    public struct HabitDTO: Codable, Sendable, Identifiable {
        public var id: UUID
        public var name: String
        public var symbol: String
        public var mineralID: MineralID
        public var kind: HabitKind
        public var period: HabitPeriod
        public var schedule: HabitSchedule
        public var noteLabel: String
        public var sortOrder: Int
        public var isResting: Bool
        public var isArchived: Bool
        public var createdAt: Date
        public var reminder: ReminderConfig
        public var healthMetric: HealthMetricKind
        public var locationTrigger: LocationTriggerConfig?
        public var entries: [EntryValueSnapshot]
        public var relapses: [RelapseSnapshot]
        public var vacations: [VacationSnapshot]
        public var focusSessions: [FocusSessionSnapshot]

        public init(
            id: UUID,
            name: String,
            symbol: String,
            mineralID: MineralID,
            kind: HabitKind,
            period: HabitPeriod,
            schedule: HabitSchedule,
            noteLabel: String,
            sortOrder: Int,
            isResting: Bool,
            isArchived: Bool,
            createdAt: Date,
            reminder: ReminderConfig,
            healthMetric: HealthMetricKind,
            locationTrigger: LocationTriggerConfig?,
            entries: [EntryValueSnapshot],
            relapses: [RelapseSnapshot],
            vacations: [VacationSnapshot],
            focusSessions: [FocusSessionSnapshot]
        ) {
            self.id = id
            self.name = name
            self.symbol = symbol
            self.mineralID = mineralID
            self.kind = kind
            self.period = period
            self.schedule = schedule
            self.noteLabel = noteLabel
            self.sortOrder = sortOrder
            self.isResting = isResting
            self.isArchived = isArchived
            self.createdAt = createdAt
            self.reminder = reminder
            self.healthMetric = healthMetric
            self.locationTrigger = locationTrigger
            self.entries = entries
            self.relapses = relapses
            self.vacations = vacations
            self.focusSessions = focusSessions
        }
    }

    public struct DayNoteDTO: Codable, Sendable {
        public var dayKey: String
        public var text: String
        public var photoBase64: String?
        public var isGlobalRest: Bool

        public init(dayKey: String, text: String, photoBase64: String? = nil, isGlobalRest: Bool = false) {
            self.dayKey = dayKey
            self.text = text
            self.photoBase64 = photoBase64
            self.isGlobalRest = isGlobalRest
        }
    }

    // MARK: - JSON Encode / Decode

    public static func encodeJSON(_ document: BackupDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(document)
    }

    public static func decodeJSON(_ data: Data) throws -> BackupDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let doc = try? decoder.decode(BackupDocument.self, from: data) {
            return doc
        }
        // 兼容 InlitX/streak 导出格式（尽力映射）
        if let streakDoc = try? decodeStreakFallback(data) {
            return streakDoc
        }
        return try decoder.decode(BackupDocument.self, from: data)
    }

    // MARK: - CSV Export

    public static func encodeCSV(_ document: BackupDocument) -> Data {
        var rows: [String] = ["日期,习惯,形态,数值,单位,完成度,补卡,日记"]
        let notesByKey = Dictionary(uniqueKeysWithValues: document.notes.map { ($0.dayKey, $0.text) })

        var allRows: [(dayKey: String, line: String)] = []
        for habit in document.habits {
            let unit: String
            switch habit.kind {
            case .quantity(_, _, let u): unit = u
            case .checklist: unit = "步"
            case .abstain: unit = "天"
            case .check: unit = "次"
            }
            for entry in habit.entries where entry.value > 0 {
                let frac = HabitEngine.fraction(kind: habit.kind, value: entry.value)
                let pct = "\(Int((frac * 100).rounded()))%"
                let note = notesByKey[entry.dayKey] ?? ""
                let fields = [
                    entry.dayKey,
                    habit.name,
                    habit.kind.title,
                    DayCalendar.number(entry.value),
                    unit,
                    pct,
                    entry.isRepaired ? "是" : "否",
                    note
                ].map(csvEscape)
                allRows.append((entry.dayKey, fields.joined(separator: ",")))
            }
        }

        allRows.sort { $0.dayKey > $1.dayKey }
        rows.append(contentsOf: allRows.map(\.line))
        // 带 UTF-8 BOM，方便 Numbers / Excel 直接打开不乱码
        let text = "\u{FEFF}" + rows.joined(separator: "\n")
        return Data(text.utf8)
    }

    private static func csvEscape(_ raw: String) -> String {
        let needsQuotes = raw.contains(",") || raw.contains("\"") || raw.contains("\n") || raw.contains("\r")
        guard needsQuotes else { return raw }
        return "\"" + raw.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: - Third-party Streak Migration (InlitX/streak v2 + legacy v1)

    private struct StreakV2Payload: Decodable {
        struct CompletionV2: Decodable {
            var date: String?
            var numberOfCompletions: Double?
            var hour: Int?
            var minute: Int?
        }
        struct VacationV2: Decodable {
            var start: String
            var end: String?
        }
        struct SubstepV2: Decodable {
            var title: String?
            var name: String?
        }
        struct HabitV2: Decodable {
            var id: String?
            var name: String?
            var title: String?
            var icon: String?
            var category: String?
            var description: String?
            var color: Int64?
            var order: Int?
            var numberOfCompletionsPerDay: Double?
            var completions: [String: CompletionV2]?
            var interval: Int?
            var targetFrequency: Int?
            var scheduleWeekdays: [Int]?
            var scheduleEvery: Int?
            var createdAt: String?
            var kind: Int?
            var unitLabel: String?
            var incrementAmount: Double?
            var substeps: [SubstepV2]?
            var vacations: [VacationV2]?
            var restDays: [Int]?
            // v1 fallback maps
            var target: Double?
            var unit: String?
            var entries: [String: Double]?
            var records: [String: Double]?
        }
        var app: String?
        var version: Int?
        var habits: [HabitV2]?
    }

    private static func decodeStreakFallback(_ data: Data) throws -> BackupDocument {
        let payload = try JSONDecoder().decode(StreakV2Payload.self, from: data)
        guard let rawHabits = payload.habits, !rawHabits.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let cal = DayCalendar.calendar
        let todayKey = DayCalendar.dayKey(offset: 0, calendar: cal)

        let mapped: [HabitDTO] = rawHabits.enumerated().map { index, item in
            let title = (item.name ?? item.title ?? "导入的习惯 \(index + 1)")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let habitID = item.id.flatMap(UUID.init(uuidString:)) ?? UUID()
            let createdAt = parseFlexibleDate(item.createdAt) ?? .now

            // 1. 形态映射
            let habitKind: HabitKind
            if let substeps = item.substeps, !substeps.isEmpty {
                let titles = substeps.compactMap { $0.title ?? $0.name }.filter { !$0.isEmpty }
                habitKind = titles.isEmpty ? .check : .checklist(steps: titles)
            } else if item.kind == 2 {
                habitKind = .abstain(since: DayCalendar.startOfDay(createdAt, calendar: cal), previousBest: 0)
            } else if let perDay = item.numberOfCompletionsPerDay, perDay > 1 {
                habitKind = .quantity(
                    target: perDay,
                    step: max(1, item.incrementAmount ?? 1),
                    unit: (item.unitLabel?.isEmpty == false ? item.unitLabel! : "次")
                )
            } else if let target = item.target, target > 1 {
                habitKind = .quantity(target: target, step: max(1, (target / 4).rounded()), unit: item.unit ?? "次")
            } else {
                habitKind = .check
            }

            // 2. 周期规则映射（Streak interval: 0=每日, 1=每周N次, 2=每月N次, 3=指定星期, 4=每隔N天）
            let schedule: HabitSchedule
            switch item.interval ?? 0 {
            case 1:
                schedule = .weeklyCount(max(1, min(6, item.targetFrequency ?? 3)))
            case 2:
                schedule = .monthlyCount(max(1, min(28, item.targetFrequency ?? 12)))
            case 3:
                let days = (item.scheduleWeekdays ?? []).filter { (1...7).contains($0) }.sorted()
                schedule = days.isEmpty ? .daily : .specificWeekdays(days)
            case 4:
                let anchor = DayCalendar.dayKey(for: createdAt, calendar: cal)
                schedule = .everyNDays(max(2, item.scheduleEvery ?? 2), anchorDayKey: anchor)
            default:
                let restSet = Set((item.restDays ?? []).filter { (1...7).contains($0) })
                if !restSet.isEmpty && restSet.count < 7 {
                    let activeDays = (1...7).filter { !restSet.contains($0) }
                    schedule = .specificWeekdays(activeDays)
                } else {
                    schedule = .daily
                }
            }

            // 3. 打卡记录映射（支持 Streak v2 的 "dd-MM-yyyy" 与精确时分，兼容 v1 的 "yyyy-MM-dd"）
            var entries: [EntryValueSnapshot] = []
            if let comps = item.completions {
                for (rawKey, rec) in comps {
                    let val = rec.numberOfCompletions ?? 1.0
                    guard val > 0, let dayKey = normalizeStreakDayKey(rec.date ?? rawKey) else { continue }
                    var completedAt: Date? = nil
                    if let d = DayCalendar.date(fromDayKey: dayKey, calendar: cal) {
                        let h = max(0, min(23, rec.hour ?? 12))
                        let m = max(0, min(59, rec.minute ?? 0))
                        completedAt = cal.date(bySettingHour: h, minute: m, second: 0, of: d)
                    }
                    entries.append(EntryValueSnapshot(
                        dayKey: dayKey,
                        value: val,
                        completedStepsMask: 0,
                        isRepaired: false,
                        completedAt: completedAt
                    ))
                }
            } else {
                let rawMap = item.entries ?? item.records ?? [:]
                for (k, v) in rawMap where v > 0 {
                    if let dayKey = normalizeStreakDayKey(k) {
                        entries.append(EntryValueSnapshot(dayKey: dayKey, value: v, isRepaired: false))
                    }
                }
            }
            entries.sort { $0.dayKey < $1.dayKey }

            // 4. 假期记录映射（保留历史单日/多日假期，以及无结束日期的进行中假期）
            var vacations: [VacationSnapshot] = []
            var ongoingRest = false
            for v in (item.vacations ?? []) {
                guard let startKey = normalizeStreakDayKey(v.start) else { continue }
                let endKey = v.end.flatMap { normalizeStreakDayKey($0) }
                vacations.append(VacationSnapshot(startDayKey: startKey, endDayKey: endKey, reason: ""))
                if endKey == nil && startKey <= todayKey {
                    ongoingRest = true
                }
            }

            // 5. 颜色与图标映射（从原色映射至最契合的矿物十色）
            let mineral = item.color.map { nearestMineral(argb: $0) } ?? MineralID.suggested(forIndex: index)
            let symbol = mapStreakSymbol(icon: item.icon, name: title, description: item.description)
            let noteLabel = (item.description ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            return HabitDTO(
                id: habitID,
                name: title,
                symbol: symbol,
                mineralID: mineral,
                kind: habitKind,
                period: .allDay,
                schedule: schedule,
                noteLabel: noteLabel,
                sortOrder: ongoingRest ? 100 + (item.order ?? index) : (item.order ?? index),
                isResting: ongoingRest,
                isArchived: false,
                createdAt: createdAt,
                reminder: ReminderConfig(),
                healthMetric: .none,
                locationTrigger: nil,
                entries: entries,
                relapses: [],
                vacations: vacations,
                focusSessions: []
            )
        }

        // 按 sortOrder 归一化为 0, 1, 2…（进行中活跃习惯排在休假习惯之前）
        let normalized = mapped
            .sorted { $0.sortOrder < $1.sortOrder }
            .enumerated()
            .map { idx, dto -> HabitDTO in
                var copy = dto
                copy.sortOrder = idx
                return copy
            }

        return BackupDocument(habits: normalized, notes: [])
    }

    /// 规范化日期键：同时支持 `"dd-MM-yyyy"`（Streak v2）与 `"yyyy-MM-dd..."`（ISO / v1）。
    private static func normalizeStreakDayKey(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 10 else { return nil }
        let prefix10 = String(trimmed.prefix(10))
        let parts = prefix10.split(separator: "-")
        guard parts.count == 3 else { return nil }
        if parts[0].count == 4, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) {
            return String(format: "%04d-%02d-%02d", y, m, d)
        }
        if parts[2].count == 4, let d = Int(parts[0]), let m = Int(parts[1]), let y = Int(parts[2]) {
            return String(format: "%04d-%02d-%02d", y, m, d)
        }
        return nil
    }

    private static func parseFlexibleDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: raw) { return d }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: raw) { return d }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            df.dateFormat = fmt
            if let d = df.date(from: raw) { return d }
        }
        return nil
    }

    /// 将 Flutter/Streak 的 ARGB Int 按色相优先感知距离映射到最契合的矿物十色。
    private static func nearestMineral(argb: Int64) -> MineralID {
        let u = UInt32(truncatingIfNeeded: argb)
        let r = Double((u >> 16) & 0xFF) / 255.0
        let g = Double((u >> 8) & 0xFF) / 255.0
        let b = Double(u & 0xFF) / 255.0

        func rgbToHSB(_ r: Double, _ g: Double, _ b: Double) -> (h: Double, s: Double, v: Double) {
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let delta = maxC - minC
            let s = maxC > 0 ? delta / maxC : 0
            var h = 0.0
            if delta > 0.0001 {
                if maxC == r { h = ((g - b) / delta).truncatingRemainder(dividingBy: 6) }
                else if maxC == g { h = (b - r) / delta + 2 }
                else { h = (r - g) / delta + 4 }
                h *= 60
                if h < 0 { h += 360 }
            }
            return (h, s, maxC)
        }

        let target = rgbToHSB(r, g, b)
        if target.s < 0.08 { return .graphite }

        let palette: [(MineralID, UInt32)] = [
            (.celadon,    0x7FA99B),
            (.indigoMist, 0x6E86A8),
            (.wisteria,   0x9587B0),
            (.roseClay,   0xC08A8A),
            (.ochre,      0xC49A5C),
            (.moss,       0x8C9A62),
            (.cinnabar,   0xC46F5A),
            (.glacier,    0x6FA3B5),
            (.sandalwood, 0xA48772)
        ]

        var best: MineralID = .celadon
        var bestScore = Double.greatestFiniteMagnitude
        for (id, hex) in palette {
            let pr = Double((hex >> 16) & 0xFF) / 255.0
            let pg = Double((hex >> 8) & 0xFF) / 255.0
            let pb = Double(hex & 0xFF) / 255.0
            let p = rgbToHSB(pr, pg, pb)
            let rawDiff = abs(target.h - p.h)
            let hueDiff = min(rawDiff, 360.0 - rawDiff)
            if hueDiff < bestScore {
                bestScore = hueDiff
                best = id
            }
        }
        return best
    }

    private static func mapStreakSymbol(icon: String?, name: String, description: String?) -> String {
        let combined = "\(name) \(description ?? "")"
        if combined.contains("出境") || combined.contains("航班") || combined.contains("旅行") {
            return "airplane"
        }
        switch icon?.lowercased() {
        case "briefcase", "work": return "briefcase"
        case "book", "bookopen": return "book.closed"
        case "droplet", "water": return "drop"
        case "run", "running": return "figure.run"
        case "brain", "meditation": return "wind"
        case "heart": return "heart"
        case "dumbbell": return "dumbbell"
        case "moon": return "moon.stars"
        case "sun": return "sun.horizon"
        case "pencil", "pen": return "pencil.line"
        case "coffee": return "cup.and.saucer"
        case "music": return "music.note"
        case "usercheck": return "graduationcap"
        default: return "leaf"
        }
    }
}
