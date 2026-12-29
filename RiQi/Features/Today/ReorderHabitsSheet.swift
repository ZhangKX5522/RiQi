import SwiftUI
import RiQiCore
import RiQiDesign

/// 地层拖拽排序（设计指南 §4.3：抬起放大 1.02 + 极轻阴影 / 深色发丝线提亮，配 grip / drop 触感）。
struct ReorderHabitsSheet: View {
    @Bindable var store: HabitStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var periodBuckets: [HabitPeriod: [HabitSnapshot]] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("排列地层")
                        .font(.dsDate)
                        .foregroundStyle(theme.textPrimary)
                    Text("长按右侧手柄上下拖拽，或轻点调整时段。")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                GlassIconButton(symbol: "checkmark", label: "完成") {
                    Haptics.shared.play(.drop)
                    dismiss()
                }
            }
            .padding(Space.l)

            List {
                ForEach(HabitPeriod.allCases) { period in
                    let items = periodBuckets[period] ?? []
                    Section {
                        if items.isEmpty {
                            Text("此时段暂无习惯")
                                .font(.dsCaption)
                                .foregroundStyle(theme.textTertiary)
                                .listRowBackground(theme.elevated)
                                .listRowSeparatorTint(theme.hairline)
                        } else {
                            ForEach(items) { h in
                                HStack(spacing: Space.m) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(h.mineral.pigment)
                                        .frame(width: 4, height: 28)
                                    Image(systemName: h.symbol)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(h.mineral.pigment)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(h.name)
                                            .font(.dsHabit)
                                            .foregroundStyle(theme.textPrimary)
                                        Text(h.cadence)
                                            .font(.dsCaption)
                                            .foregroundStyle(theme.textSecondary)
                                    }
                                    Spacer()
                                    Menu {
                                        ForEach(HabitPeriod.allCases) { targetPeriod in
                                            if targetPeriod != period {
                                                Button("移至\(targetPeriod.title)") {
                                                    moveHabit(h, from: period, to: targetPeriod)
                                                }
                                            }
                                        }
                                    } label: {
                                        Text(period.title)
                                            .font(.dsMicro)
                                            .foregroundStyle(theme.textTertiary)
                                            .padding(.horizontal, 8)
                                            .frame(height: 24)
                                            .overlay {
                                                Capsule().strokeBorder(theme.hairline, lineWidth: 0.5)
                                            }
                                    }
                                }
                                .padding(.vertical, 4)
                                .listRowBackground(theme.elevated)
                                .listRowSeparatorTint(theme.hairline)
                            }
                            .onMove { source, destination in
                                var list = periodBuckets[period] ?? []
                                list.move(fromOffsets: source, toOffset: destination)
                                periodBuckets[period] = list
                                Haptics.shared.play(.drop)
                                store.reorder(orderedIDs: list.map(\.id), in: period)
                            }
                        }
                    } header: {
                        MicroLabel("\(period.title) · \(period.latin)")
                            .padding(.top, Space.xs)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
        }
        .background(theme.elevated)
        .presentationDetents([.large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
        .onAppear { syncBuckets() }
    }

    private func syncBuckets() {
        var map: [HabitPeriod: [HabitSnapshot]] = [:]
        for p in HabitPeriod.allCases {
            map[p] = store.habits.filter { $0.period == p }
        }
        periodBuckets = map
    }

    private func moveHabit(_ h: HabitSnapshot, from: HabitPeriod, to: HabitPeriod) {
        Haptics.shared.play(.grip)
        var source = periodBuckets[from] ?? []
        source.removeAll { $0.id == h.id }
        var dest = periodBuckets[to] ?? []
        var moved = h
        moved.period = to
        dest.append(moved)
        periodBuckets[from] = source
        periodBuckets[to] = dest
        store.reorder(orderedIDs: source.map(\.id), in: from)
        store.reorder(orderedIDs: dest.map(\.id), in: to)
        Haptics.shared.play(.drop)
    }
}
