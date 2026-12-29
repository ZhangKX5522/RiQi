import SwiftUI
import UniformTypeIdentifiers
import RiQiCore
import RiQiDesign

/// 外观、触感、整理、生态集成、隐私与数据自由。
struct SettingsSheet: View {
    @Bindable var store: HabitStore

    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system
    @AppStorage(HapticStrength.storageKey) private var haptics: HapticStrength = .standard
    @AppStorage(HapticStrength.heartbeatStorageKey) private var heartbeatEnabled = false
    @AppStorage("riqi.heatmapShowValues") private var showHeatmapValues = false
    @AppStorage("riqi.biometricLockEnabled") private var biometricLockEnabled = false
    @AppStorage(RiQiModelContainer.cloudSyncPreferenceKey) private var cloudSyncEnabled = true

    @State private var showingReorder = false
    @State private var showingArchived = false
    @State private var showingImporter = false
    @State private var jsonExportURL: URL? = nil
    @State private var csvExportURL: URL? = nil
    @State private var feedbackMessage: String? = nil
    @State private var healthSyncing = false

    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                HStack {
                    Text("设置")
                        .font(.dsDate)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    GlassIconButton(symbol: "xmark", label: "关闭") { dismiss() }
                }

                // 外观：纸 · 墨 · 夜
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("外观")
                    HStack(spacing: Space.s) {
                        ForEach(Appearance.allCases) { a in
                            Button {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.settle) { appearance = a }
                            } label: {
                                VStack(alignment: .center, spacing: Space.xs) {
                                    swatch(for: a.theme(for: scheme), selected: appearance == a)
                                    Text(a.title).font(.dsHabit).foregroundStyle(theme.textPrimary)
                                    Text(a.subtitle)
                                        .font(.dsSerif(size: 10, weight: .medium))
                                        .foregroundStyle(theme.textTertiary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }

                // 触感
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("触感")
                    HStack(spacing: Space.l) {
                        ForEach(HapticStrength.allCases) { h in
                            Button {
                                haptics = h
                                Haptics.shared.play(.tap)
                            } label: {
                                Text(h.title)
                                    .font(.dsHabit)
                                    .foregroundStyle(haptics == h ? theme.textPrimary : theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Toggle("专注计时每分钟轻脉动", isOn: $heartbeatEnabled)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                        .tint(Mineral.celadon.pigment)
                        .padding(.top, Space.xs)
                }

                Hairline()

                // 显示与整理
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("地层与视图")
                    Toggle("热力图内显示数值", isOn: $showHeatmapValues)
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                        .tint(Mineral.celadon.pigment)

                    settingsRow(title: "排列地层顺序", detail: "\(store.habits.count) 项") {
                        Haptics.shared.play(.tick)
                        showingReorder = true
                    }

                    settingsRow(title: "已归档的习惯", detail: "\(store.archivedHabits.count) 项") {
                        Haptics.shared.play(.tick)
                        showingArchived = true
                    }
                }

                Hairline()

                // 系统生态集成
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("系统生态")

                    settingsRow(
                        title: "提醒通知",
                        detail: NotificationManager.shared.authorizationLabel
                    ) {
                        Task {
                            let granted = await NotificationManager.shared.requestAuthorization()
                            if granted {
                                NotificationManager.shared.syncAllReminders(for: store.habits)
                                showFeedback("已同步全部习惯提醒。")
                            } else {
                                showFeedback("可在系统设置中开启通知权限。")
                            }
                        }
                    }

                    settingsRow(
                        title: "Apple 健康自动记录",
                        detail: healthSyncing ? "同步中…" : (HealthSyncManager.shared.isAvailable ? "立即同步" : "当前设备不可用")
                    ) {
                        Task {
                            healthSyncing = true
                            let updated = await HealthSyncManager.shared.syncAll(store: store)
                            healthSyncing = false
                            if updated > 0 {
                                Haptics.shared.play(.tap)
                                showFeedback("已从 Apple 健康更新 \(updated) 项习惯。")
                            } else {
                                showFeedback("已完成健康数据检查。")
                            }
                        }
                    }

                    let locCount = store.habits.filter { $0.locationTrigger?.isConfigured == true }.count
                    settingsRow(
                        title: "地点自动化",
                        detail: locCount > 0 ? "\(locCount) 处感应中" : "未设定"
                    ) {
                        LocationAutomationManager.shared.requestAuthorizationAndSync(habits: store.habits)
                        showFeedback(locCount > 0 ? "已更新地点围栏监听。" : "可在习惯编辑页绑定地点自动记录。")
                    }
                }

                Hairline()

                // 隐私与同步
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("隐私与同步")

                    Toggle("面容或触控锁定", isOn: $biometricLockEnabled)
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                        .tint(Mineral.celadon.pigment)

                    Toggle("iCloud 私有同步", isOn: $cloudSyncEnabled)
                        .font(.dsBody)
                        .foregroundStyle(theme.textPrimary)
                        .tint(Mineral.celadon.pigment)

                    Text("无需账号。记录保存在本机，并在开启后通过你的个人 iCloud 加密同步。")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textTertiary)
                }

                Hairline()

                // 数据自由：JSON / CSV 导出与导入
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("数据自由")

                    HStack(spacing: Space.s) {
                        if let jsonURL = jsonExportURL {
                            ShareLink(item: jsonURL) {
                                exportPill("导出 JSON")
                            }
                        }
                        if let csvURL = csvExportURL {
                            ShareLink(item: csvURL) {
                                exportPill("导出 CSV")
                            }
                        }
                        Button {
                            Haptics.shared.play(.tick)
                            showingImporter = true
                        } label: {
                            exportPill("导入备份")
                        }
                        .buttonStyle(.plain)
                    }

                    if let feedbackMessage {
                        Text(feedbackMessage)
                            .font(.dsCaption)
                            .foregroundStyle(theme.textSecondary)
                            .padding(.top, 4)
                    }
                }

                Hairline()

                // 关于
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("日砌 · Tessera")
                        .font(.dsHabit)
                        .foregroundStyle(theme.textPrimary)
                    Text("安静如纸，温润如瓷；记录每一天，也温柔地接住每一次中断。")
                        .font(.dsJournal.italic())
                        .foregroundStyle(theme.textSecondary)
                    Text("v1.0 · 本地优先，无账号，无追踪")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textTertiary)
                        .padding(.top, Space.xs)
                }
            }
            .padding(Space.l)
            .padding(.top, Space.s)
        }
        .scrollIndicators(.hidden)
        .background(theme.elevated)
        .presentationDetents([.large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
        .onAppear { prepareExportFiles() }
        .sheet(isPresented: $showingReorder) {
            ReorderHabitsSheet(store: store).dsThemeRoot()
        }
        .sheet(isPresented: $showingArchived) {
            ArchivedHabitsSheet(store: store).dsThemeRoot()
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let imported = try store.importBackupData(data)
                    Haptics.shared.play(.daDum)
                    showFeedback("已导入 \(imported.habitsImported) 项习惯与 \(imported.entriesImported) 条记录。")
                    prepareExportFiles()
                } catch {
                    Haptics.shared.play(.thud)
                    showFeedback("无法读取该备份文件。")
                }
            case .failure:
                break
            }
        }
    }

    private func settingsRow(title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.dsBody)
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Text(detail)
                    .font(.dsCaption)
                    .foregroundStyle(theme.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func exportPill(_ title: String) -> some View {
        Text(title)
            .font(.dsCaption.weight(.medium))
            .foregroundStyle(theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 40)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                    .strokeBorder(theme.hairline, lineWidth: 0.75)
            }
    }

    private func prepareExportFiles() {
        let dir = FileManager.default.temporaryDirectory
        let dateTag = DayCalendar.dayKey(for: store.referenceDate)
        if let jsonData = try? store.exportJSONData() {
            let url = dir.appendingPathComponent("RiQi-Backup-\(dateTag).json")
            try? jsonData.write(to: url, options: .atomic)
            jsonExportURL = url
        }
        let csvData = store.exportCSVData()
        let csvURL = dir.appendingPathComponent("RiQi-Records-\(dateTag).csv")
        try? csvData.write(to: csvURL, options: .atomic)
        csvExportURL = csvURL
    }

    private func showFeedback(_ message: String) {
        withAnimation(Motion.settle) { feedbackMessage = message }
    }

    /// 一张迷你"页面"：画布色 + 三条地层
    private func swatch(for t: Theme, selected: Bool) -> some View {
        VStack(spacing: 0) {
            t.canvas.frame(height: 22)
            Mineral.celadon.color.frame(height: 11)
            Mineral.ochre.color.frame(height: 11)
            t.canvas.frame(height: 9)
            t.canvas.frame(height: 17)
        }
        .environment(\.colorScheme, t.scheme)
        .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                .strokeBorder(theme.hairline, lineWidth: 0.5)
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: Radius.s + 3, style: .continuous)
                    .strokeBorder(theme.textPrimary, lineWidth: 1.25)
                    .padding(-3)
            }
        }
    }
}

// MARK: - Archived Habits Sheet

private struct ArchivedHabitsSheet: View {
    @Bindable var store: HabitStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack {
                    Text("已归档")
                        .font(.dsDate)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    GlassIconButton(symbol: "xmark", label: "关闭") { dismiss() }
                }

                if store.archivedHabits.isEmpty {
                    Text("暂无归档的习惯。归档后的习惯会完整保留所有历史砖块。")
                        .font(.dsJournal.italic())
                        .foregroundStyle(theme.textTertiary)
                        .padding(.top, Space.xl)
                } else {
                    VStack(spacing: 0) {
                        ForEach(store.archivedHabits) { h in
                            HStack(spacing: Space.m) {
                                Image(systemName: h.symbol)
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(h.mineral.pigment)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.name).font(.dsHabit).foregroundStyle(theme.textPrimary)
                                    Text("最佳连续 \(h.bestStreak) 天 · 累计 \(store.totalCompletedDays(of: h)) 天")
                                        .font(.dsCaption)
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                                Button("恢复") {
                                    Haptics.shared.play(.tap)
                                    withAnimation(Motion.settle) {
                                        store.setArchived(h, archived: false)
                                    }
                                }
                                .font(.dsCaption.weight(.medium))
                                .foregroundStyle(theme.textPrimary)
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .overlay { Capsule().strokeBorder(theme.hairline, lineWidth: 0.75) }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, Space.m)
                            Hairline()
                        }
                    }
                }
            }
            .padding(Space.l)
            .padding(.top, Space.s)
        }
        .background(theme.elevated)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
    }
}
