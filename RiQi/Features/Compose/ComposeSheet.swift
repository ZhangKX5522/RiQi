import SwiftUI
import RiQiCore
import RiQiDesign

/// 新建与编辑 · 砌一块新砖
/// 顶部是实时预览的地层：改名字、形态、颜色、目标，预览即刻被浸没呈现。
struct ComposeSheet: View {
    @Bindable var store: HabitStore
    var editing: HabitSnapshot? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    @State private var name: String
    @State private var kindIndex: Int
    @State private var mineral: Mineral
    @State private var period: HabitSnapshot.Period
    @State private var symbol: String
    @State private var symbolCategoryID: String = SymbolCatalog.categories[0].id
    @State private var noteLabel: String

    // Quantity config
    @State private var targetText: String
    @State private var stepText: String
    @State private var unitText: String

    // Checklist config
    @State private var checklistSteps: [String]
    @State private var newStepDraft = ""

    // Abstain config
    @State private var abstainStartDate: Date

    // Schedule config
    @State private var scheduleMode: Int // 0=每天 1=每周N次 2=每月N次 3=指定星期 4=每隔N天
    @State private var weeklyTarget: Int
    @State private var monthlyTarget: Int
    @State private var selectedWeekdays: Set<Int>
    @State private var intervalDays: Int

    // Reminder & Automation
    @State private var reminderEnabled: Bool
    @State private var reminderTime: Date
    @State private var reminderMessage: String
    @State private var healthMetric: HealthMetricKind
    @State private var showAutomation = false
    @State private var locationEnabled: Bool
    @State private var placeName: String
    @State private var locationLat: Double
    @State private var locationLon: Double
    @State private var locationRadius: Double
    @State private var locationDwell: Int
    @State private var showLocationPicker = false

    private let kinds: [(String, String)] = [
        ("普通", "做了，或没做"),
        ("量化", "朝一个数字前进，如 2,000 ml"),
        ("清单", "拆成几步，全部勾选即完成"),
        ("戒除", "记录远离它的每一天")
    ]
    private let unitPresets = ["ml", "页", "分钟", "公里", "步", "杯", "次"]
    private let scheduleLabels = ["每天", "每周", "每月", "星期", "间隔"]

    init(store: HabitStore, editing: HabitSnapshot? = nil) {
        self.store = store
        self.editing = editing

        if let e = editing {
            _name = State(initialValue: e.name)
            _mineral = State(initialValue: e.mineral)
            _period = State(initialValue: e.period)
            _symbol = State(initialValue: e.symbol)
            _noteLabel = State(initialValue: e.noteLabel)

            switch e.kind {
            case .check:
                _kindIndex = State(initialValue: 0)
                _targetText = State(initialValue: "2000")
                _stepText = State(initialValue: "250")
                _unitText = State(initialValue: "ml")
                _checklistSteps = State(initialValue: ["第一步", "第二步", "第三步"])
                _abstainStartDate = State(initialValue: .now)
            case .quantity(let t, let s, let u):
                _kindIndex = State(initialValue: 1)
                _targetText = State(initialValue: Fmt.number(t).replacingOccurrences(of: ",", with: ""))
                _stepText = State(initialValue: Fmt.number(s).replacingOccurrences(of: ",", with: ""))
                _unitText = State(initialValue: u)
                _checklistSteps = State(initialValue: ["第一步", "第二步", "第三步"])
                _abstainStartDate = State(initialValue: .now)
            case .checklist(let steps):
                _kindIndex = State(initialValue: 2)
                _targetText = State(initialValue: "2000")
                _stepText = State(initialValue: "250")
                _unitText = State(initialValue: "ml")
                _checklistSteps = State(initialValue: steps)
                _abstainStartDate = State(initialValue: .now)
            case .abstain(let since, _):
                _kindIndex = State(initialValue: 3)
                _targetText = State(initialValue: "2000")
                _stepText = State(initialValue: "250")
                _unitText = State(initialValue: "ml")
                _checklistSteps = State(initialValue: ["第一步", "第二步", "第三步"])
                _abstainStartDate = State(initialValue: since)
            }

            switch e.schedule {
            case .daily:
                _scheduleMode = State(initialValue: 0)
                _weeklyTarget = State(initialValue: 3)
                _monthlyTarget = State(initialValue: 12)
                _selectedWeekdays = State(initialValue: [1, 3, 5])
                _intervalDays = State(initialValue: 2)
            case .weeklyCount(let n):
                _scheduleMode = State(initialValue: 1)
                _weeklyTarget = State(initialValue: n)
                _monthlyTarget = State(initialValue: 12)
                _selectedWeekdays = State(initialValue: [1, 3, 5])
                _intervalDays = State(initialValue: 2)
            case .monthlyCount(let n):
                _scheduleMode = State(initialValue: 2)
                _weeklyTarget = State(initialValue: 3)
                _monthlyTarget = State(initialValue: n)
                _selectedWeekdays = State(initialValue: [1, 3, 5])
                _intervalDays = State(initialValue: 2)
            case .specificWeekdays(let days):
                _scheduleMode = State(initialValue: 3)
                _weeklyTarget = State(initialValue: 3)
                _monthlyTarget = State(initialValue: 12)
                _selectedWeekdays = State(initialValue: Set(days))
                _intervalDays = State(initialValue: 2)
            case .everyNDays(let n, _):
                _scheduleMode = State(initialValue: 4)
                _weeklyTarget = State(initialValue: 3)
                _monthlyTarget = State(initialValue: 12)
                _selectedWeekdays = State(initialValue: [1, 3, 5])
                _intervalDays = State(initialValue: n)
            }

            _reminderEnabled = State(initialValue: e.reminder.enabled)
            let remDate = Fmt.calendar.date(bySettingHour: e.reminder.hour, minute: e.reminder.minute, second: 0, of: .now) ?? .now
            _reminderTime = State(initialValue: remDate)
            _reminderMessage = State(initialValue: e.reminder.message)
            _healthMetric = State(initialValue: e.healthMetric)
            _locationEnabled = State(initialValue: e.locationTrigger?.enabled ?? false)
            _placeName = State(initialValue: e.locationTrigger?.placeName ?? "")
            _locationLat = State(initialValue: e.locationTrigger?.latitude ?? 0)
            _locationLon = State(initialValue: e.locationTrigger?.longitude ?? 0)
            _locationRadius = State(initialValue: e.locationTrigger?.radiusMeters ?? 150)
            _locationDwell = State(initialValue: e.locationTrigger?.dwellMinutes ?? 15)
        } else {
            _name = State(initialValue: "")
            _kindIndex = State(initialValue: 0)
            _mineral = State(initialValue: Mineral.suggested(forIndex: store.habits.count))
            _period = State(initialValue: .allDay)
            _symbol = State(initialValue: "leaf")
            _noteLabel = State(initialValue: "")
            _targetText = State(initialValue: "2000")
            _stepText = State(initialValue: "250")
            _unitText = State(initialValue: "ml")
            _checklistSteps = State(initialValue: ["准备", "执行", "收尾"])
            _abstainStartDate = State(initialValue: .now)
            _scheduleMode = State(initialValue: 0)
            _weeklyTarget = State(initialValue: 3)
            _monthlyTarget = State(initialValue: 12)
            _selectedWeekdays = State(initialValue: [1, 3, 5])
            _intervalDays = State(initialValue: 2)
            _reminderEnabled = State(initialValue: false)
            _reminderTime = State(initialValue: Fmt.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now)
            _reminderMessage = State(initialValue: "")
            _healthMetric = State(initialValue: .none)
            _locationEnabled = State(initialValue: false)
            _placeName = State(initialValue: "")
            _locationLat = State(initialValue: 0)
            _locationLon = State(initialValue: 0)
            _locationRadius = State(initialValue: 150)
            _locationDwell = State(initialValue: 15)
        }
    }

    private var resolvedKind: HabitKind {
        switch kindIndex {
        case 1:
            let t = max(1, Double(targetText) ?? 2000)
            let s = max(0.5, Double(stepText) ?? 250)
            let u = unitText.trimmingCharacters(in: .whitespacesAndNewlines)
            return .quantity(target: t, step: s, unit: u.isEmpty ? "次" : u)
        case 2:
            let cleaned = checklistSteps.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            return .checklist(steps: cleaned.isEmpty ? ["第一步"] : cleaned)
        case 3:
            let prevBest: Int
            if let e = editing, case .abstain(_, let pb) = e.kind { prevBest = pb } else { prevBest = 0 }
            return .abstain(since: DayCalendar.startOfDay(abstainStartDate), previousBest: prevBest)
        default:
            return .check
        }
    }

    private var resolvedSchedule: HabitSchedule {
        if kindIndex == 3 { return .daily }
        switch scheduleMode {
        case 1: return .weeklyCount(weeklyTarget)
        case 2: return .monthlyCount(monthlyTarget)
        case 3:
            let sorted = selectedWeekdays.sorted()
            return sorted.isEmpty ? .daily : .specificWeekdays(sorted)
        case 4:
            return .everyNDays(intervalDays, anchorDayKey: DayCalendar.dayKey(for: store.referenceDate))
        default:
            return .daily
        }
    }

    private var draft: HabitSnapshot {
        let comps = Fmt.calendar.dateComponents([.hour, .minute], from: reminderTime)
        let rem = ReminderConfig(
            enabled: reminderEnabled,
            hour: comps.hour ?? 9,
            minute: comps.minute ?? 0,
            message: reminderMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let loc: LocationTriggerConfig? = locationEnabled && !placeName.isEmpty
            ? LocationTriggerConfig(enabled: true, placeName: placeName, latitude: locationLat,
                                    longitude: locationLon, radiusMeters: locationRadius, dwellMinutes: locationDwell)
            : nil
        return HabitSnapshot(
            id: editing?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "新的习惯" : name.trimmingCharacters(in: .whitespacesAndNewlines),
            symbol: symbol,
            mineral: mineral,
            kind: resolvedKind,
            period: period,
            schedule: resolvedSchedule,
            noteLabel: noteLabel.trimmingCharacters(in: .whitespacesAndNewlines),
            sortOrder: editing?.sortOrder ?? store.habits.count,
            streak: editing?.streak ?? 0,
            bestStreak: editing?.bestStreak ?? 0,
            isResting: editing?.isResting ?? false,
            isArchived: editing?.isArchived ?? false,
            createdAt: editing?.createdAt ?? store.referenceDate,
            reminder: rem,
            healthMetric: healthMetric,
            locationTrigger: loc
        )
    }

    private var previewDisplay: BandDisplay {
        switch resolvedKind {
        case .check:
            return BandDisplay(subtitle: "\(draft.cadence) · 预览", trailing: .check(done: false))
        case .quantity(let target, _, let unit):
            return BandDisplay(subtitle: "目标 \(Fmt.number(target)) \(unit) · \(resolvedSchedule.descriptionText)",
                               trailing: .quantity(value: Fmt.number((target * 0.62).rounded()), unit: unit))
        case .checklist(let steps):
            let done = max(1, steps.count / 2)
            let next = done < steps.count ? "下一步：\(steps[done])" : "全部完成"
            return BandDisplay(subtitle: next, trailing: .checklist(done: done, total: steps.count))
        case .abstain(let since, _):
            let days = HabitEngine.abstainDays(since: since, on: store.referenceDate)
            return BandDisplay(subtitle: "下个里程碑 \(HabitEngine.abstainMilestone(after: days)) 天",
                               trailing: .abstain(days: days))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                HStack {
                    Text(editing == nil ? "砌一块新砖" : "修整习惯")
                        .font(.dsDate)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    GlassIconButton(symbol: "xmark", label: "关闭") { dismiss() }
                }
                .padding(.horizontal, Space.l)

                StratumBand(
                    habit: draft,
                    fraction: kindIndex == 0 ? 1 : 0.62,
                    display: previewDisplay,
                    onCheckIn: {},
                    onOpen: {}
                )
                .allowsHitTesting(false)
                .animation(Motion.settle, value: mineral)
                .animation(Motion.settle, value: kindIndex)

                VStack(alignment: .leading, spacing: Space.xs) {
                    TextField("给它一个名字", text: $name)
                        .font(.dsBand)
                        .foregroundStyle(theme.textPrimary)
                    Hairline()
                }
                .padding(.horizontal, Space.l)

                group("形态") {
                    VStack(spacing: 0) {
                        ForEach(Array(kinds.enumerated()), id: \.offset) { i, k in
                            Button {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.settle) { kindIndex = i }
                            } label: {
                                HStack(spacing: Space.s) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(kindIndex == i ? mineral.pigment : theme.heatEmpty)
                                        .frame(width: 10, height: 14)
                                    Text(k.0).font(.dsHabit).foregroundStyle(theme.textPrimary)
                                    Text(k.1).font(.dsCaption).foregroundStyle(theme.textSecondary)
                                    Spacer()
                                }
                                .padding(.vertical, Space.s)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }

                // 形态专属配置
                if kindIndex == 1 {
                    quantityEditor
                } else if kindIndex == 2 {
                    checklistEditor
                } else if kindIndex == 3 {
                    abstainEditor
                } else {
                    group("备注时长（可选）") {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("例如：10 分钟", text: $noteLabel)
                                .font(.dsBody)
                                .foregroundStyle(theme.textPrimary)
                            Hairline()
                        }
                    }
                }

                // 执行周期（非戒除类）
                if kindIndex != 3 {
                    scheduleEditor
                }

                group("颜色 · \(mineral.chineseName)") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: 5),
                              spacing: Space.m) {
                        ForEach(Mineral.allCases) { m in
                            Button {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.reward) { mineral = m }
                            } label: {
                                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                                    .fill(m.pigment)
                                    .aspectRatio(0.8, contentMode: .fit)
                                    .overlay {
                                        if m == mineral {
                                            RoundedRectangle(cornerRadius: Radius.s + 3, style: .continuous)
                                                .strokeBorder(theme.textPrimary, lineWidth: 1.25)
                                                .padding(-3)
                                        }
                                    }
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(m.chineseName)
                        }
                    }
                    .padding(4)
                }

                group("时段") {
                    HStack(spacing: Space.l) {
                        ForEach(HabitSnapshot.Period.allCases) { p in
                            Button {
                                Haptics.shared.play(.tick)
                                period = p
                            } label: {
                                Text(p.title)
                                    .font(.dsHabit)
                                    .foregroundStyle(period == p ? theme.textPrimary : theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                symbolPicker

                reminderSection

                automationSection

                InkButton(title: editing == nil ? "砌下" : "保存改动") {
                    commit()
                }
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.xl)
            }
            .padding(.top, Space.xl)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(theme.elevated)
        .presentationDetents([.large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
    }

    // MARK: - Kind Sub-Editors

    private var quantityEditor: some View {
        group("量化参数") {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: Space.m) {
                    labeledField("每日目标", text: $targetText, keyboard: .decimalPad)
                    labeledField("单次步进", text: $stepText, keyboard: .decimalPad)
                    labeledField("单位", text: $unitText, keyboard: .default)
                }
                ScrollView(.horizontal) {
                    HStack(spacing: Space.xs) {
                        ForEach(unitPresets, id: \.self) { u in
                            Button {
                                Haptics.shared.play(.tick)
                                unitText = u
                            } label: {
                                Text(u)
                                    .font(.dsCaption)
                                    .foregroundStyle(unitText == u ? theme.textPrimary : theme.textTertiary)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .overlay {
                                        Capsule().strokeBorder(unitText == u ? theme.textPrimary : theme.hairline,
                                                               lineWidth: unitText == u ? 1 : 0.5)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func labeledField(_ label: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.dsMicro).foregroundStyle(theme.textTertiary)
            TextField("", text: text)
                .font(.dsNumeric)
                .keyboardType(keyboard)
                .foregroundStyle(theme.textPrimary)
                .padding(.vertical, 6)
            Hairline()
        }
        .frame(maxWidth: .infinity)
    }

    private var checklistEditor: some View {
        group("子步骤") {
            VStack(alignment: .leading, spacing: Space.xs) {
                ForEach(Array(checklistSteps.enumerated()), id: \.offset) { idx, _ in
                    HStack(spacing: Space.s) {
                        Text("\(idx + 1)")
                            .font(.dsMicro)
                            .foregroundStyle(theme.textTertiary)
                            .frame(width: 18)
                        TextField("步骤名称", text: Binding(
                            get: { checklistSteps[idx] },
                            set: { checklistSteps[idx] = $0 }
                        ))
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                        if checklistSteps.count > 1 {
                            Button {
                                Haptics.shared.play(.thud)
                                withAnimation(Motion.settle) { _ = checklistSteps.remove(at: idx) }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .foregroundStyle(theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                    Hairline()
                }
                HStack(spacing: Space.s) {
                    TextField("添一步，例如：拉伸小腿", text: $newStepDraft)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textPrimary)
                        .onSubmit(appendStep)
                    Button("添加", action: appendStep)
                        .font(.dsCaption.weight(.medium))
                        .foregroundStyle(theme.textPrimary)
                        .buttonStyle(.plain)
                        .disabled(newStepDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, 6)
            }
        }
    }

    private func appendStep() {
        let trimmed = newStepDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Haptics.shared.play(.tick)
        withAnimation(Motion.settle) {
            checklistSteps.append(trimmed)
            newStepDraft = ""
        }
    }

    private var abstainEditor: some View {
        group("起始日期") {
            DatePicker("开始远离这一天", selection: $abstainStartDate, in: ...Date.now, displayedComponents: .date)
                .font(.dsBody)
                .foregroundStyle(theme.textPrimary)
                .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }

    // MARK: - Schedule Editor

    private var scheduleEditor: some View {
        group("执行周期 · \(resolvedSchedule.descriptionText)") {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: Space.s) {
                    ForEach(Array(scheduleLabels.enumerated()), id: \.offset) { idx, title in
                        Button {
                            Haptics.shared.play(.tick)
                            withAnimation(Motion.settle) { scheduleMode = idx }
                        } label: {
                            Text(title)
                                .font(.dsCaption.weight(scheduleMode == idx ? .semibold : .regular))
                                .foregroundStyle(scheduleMode == idx ? theme.textPrimary : theme.textTertiary)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .overlay {
                                    Capsule().strokeBorder(scheduleMode == idx ? theme.textPrimary : theme.hairline,
                                                           lineWidth: scheduleMode == idx ? 1 : 0.5)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }

                if scheduleMode == 1 {
                    Stepper("每周完成 \(weeklyTarget) 次", value: $weeklyTarget, in: 1...6)
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                } else if scheduleMode == 2 {
                    Stepper("每月完成 \(monthlyTarget) 次", value: $monthlyTarget, in: 1...28)
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                } else if scheduleMode == 3 {
                    HStack(spacing: Space.xs) {
                        ForEach(1...7, id: \.self) { iso in
                            let on = selectedWeekdays.contains(iso)
                            Button {
                                Haptics.shared.play(.tick)
                                if on && selectedWeekdays.count > 1 {
                                    selectedWeekdays.remove(iso)
                                } else {
                                    selectedWeekdays.insert(iso)
                                }
                            } label: {
                                Text(DayCalendar.weekdayShort(isoWeekday: iso))
                                    .font(.dsCaption.weight(.medium))
                                    .foregroundStyle(on ? theme.canvas : theme.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(
                                        RoundedRectangle(cornerRadius: Radius.tileL, style: .continuous)
                                            .fill(on ? mineral.pigment : theme.heatEmpty)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else if scheduleMode == 4 {
                    Stepper("每隔 \(intervalDays) 天执行一次", value: $intervalDays, in: 2...14)
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                }
            }
        }
    }

    // MARK: - Symbol Picker (~120 Curated SF Symbols)

    private var symbolPicker: some View {
        let activeCategory = SymbolCatalog.categories.first { $0.id == symbolCategoryID } ?? SymbolCatalog.categories[0]
        return group("图标") {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: Space.m) {
                    ForEach(SymbolCatalog.categories) { cat in
                        Button {
                            Haptics.shared.play(.tick)
                            symbolCategoryID = cat.id
                        } label: {
                            Text(cat.title)
                                .font(.dsCaption.weight(symbolCategoryID == cat.id ? .semibold : .regular))
                                .foregroundStyle(symbolCategoryID == cat.id ? theme.textPrimary : theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: Space.s) {
                    ForEach(activeCategory.symbols, id: \.self) { s in
                        let selected = symbol == s
                        Button {
                            Haptics.shared.play(.tick)
                            symbol = s
                        } label: {
                            Image(systemName: s)
                                .font(.system(size: 18, weight: .medium))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(selected ? mineral.pigment : theme.textTertiary)
                                .frame(width: 44, height: 44)
                                .background {
                                    if selected {
                                        RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                                            .fill(mineral.pigment.opacity(0.16))
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Reminder & Automation

    private var reminderSection: some View {
        group("温和提醒") {
            VStack(alignment: .leading, spacing: Space.s) {
                Toggle("开启每日提醒", isOn: $reminderEnabled)
                    .font(.dsBody)
                    .foregroundStyle(theme.textPrimary)
                    .tint(mineral.pigment)
                if reminderEnabled {
                    DatePicker("提醒时间", selection: $reminderTime, displayedComponents: .hourAndMinute)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                    TextField(
                        HabitEngine.gentleDefaultReminder(name: draft.name, symbol: symbol, kind: resolvedKind),
                        text: $reminderMessage
                    )
                    .font(.dsCaption)
                    .foregroundStyle(theme.textPrimary)
                    .padding(.vertical, 6)
                    Hairline()
                }
            }
        }
    }

    private var automationSection: some View {
        group("生态联动（可选）") {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack {
                    Text("Apple 健康")
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    Picker("健康指标", selection: $healthMetric) {
                        ForEach(HealthMetricKind.allCases) { metric in
                            Text(metric.title).tag(metric)
                        }
                    }
                    .labelsHidden()
                    .tint(theme.textSecondary)
                }
                Hairline()
                Toggle("到达地点自动记录", isOn: $locationEnabled)
                    .font(.dsBody)
                    .foregroundStyle(theme.textPrimary)
                    .tint(mineral.pigment)
                if locationEnabled {
                    VStack(alignment: .leading, spacing: Space.s) {
                        TextField("地点名称，如：健身房、图书馆", text: $placeName)
                            .font(.dsCaption)
                            .foregroundStyle(theme.textPrimary)
                            .padding(.vertical, 4)
                        Hairline()
                        HStack {
                            Text("停留时长：\(locationDwell) 分钟")
                                .font(.dsCaption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Stepper("", value: $locationDwell, in: 5...90, step: 5)
                                .labelsHidden()
                        }
                        HStack {
                            Text("感应半径：\(Int(locationRadius)) 米")
                                .font(.dsCaption)
                                .foregroundStyle(theme.textSecondary)
                            Spacer()
                            Stepper("", value: $locationRadius, in: 50...500, step: 50)
                                .labelsHidden()
                        }
                        Button {
                            LocationAutomationManager.shared.captureCurrentCoordinate { coord in
                                if let coord {
                                    locationLat = coord.latitude
                                    locationLon = coord.longitude
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "location")
                                Text(locationLat == 0 && locationLon == 0
                                     ? "设为当前所在位置"
                                     : String(format: "已记录坐标 %.4f, %.4f", locationLat, locationLon))
                            }
                            .font(.dsCaption)
                            .foregroundStyle(theme.textPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func commit() {
        let saved = draft
        Haptics.shared.play(.daDum)
        if editing != nil {
            store.update(saved)
        } else {
            store.add(saved)
        }
        NotificationManager.shared.syncReminder(for: saved)
        LocationAutomationManager.shared.syncRegions(for: store.habits)
        dismiss()
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            MicroLabel(title)
            content()
        }
        .padding(.horizontal, Space.l)
    }
}
