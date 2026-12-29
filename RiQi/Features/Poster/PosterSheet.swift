import SwiftUI
import UIKit
import RiQiCore
import RiQiDesign

/// 分享海报规格与模板（设计指南 §10）。
enum PosterTemplate: String, CaseIterable, Identifiable {
    case annual = "砌"
    case number = "数"
    case journal = "记"

    var id: String { rawValue }
    var subtitle: String {
        switch self {
        case .annual: "年度画卷"
        case .number: "极简大数字"
        case .journal: "手账页"
        }
    }
}

enum PosterRatio: String, CaseIterable, Identifiable {
    case story = "9:16"
    case feed = "4:5"
    case square = "1:1"

    var id: String { rawValue }

    /// 逻辑画布尺寸（配合 scale: 3 渲染为 1080×1920 / 1080×1350 / 1080×1080）
    var logicalSize: CGSize {
        switch self {
        case .story: CGSize(width: 360, height: 640)
        case .feed: CGSize(width: 360, height: 450)
        case .square: CGSize(width: 360, height: 360)
        }
    }

    var aspectRatio: CGFloat { logicalSize.width / logicalSize.height }
}

/// 分享海报工坊。
struct PosterSheet: View {
    @Bindable var store: HabitStore
    @State var template: PosterTemplate
    @State var ratio: PosterRatio = .feed
    @State var habit: HabitSnapshot?
    var year: Int
    var journalDay: Int

    @State private var showSeal = true
    @State private var savedNotice: String? = nil
    @State private var shareURL: URL? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    init(
        store: HabitStore,
        initialTemplate: PosterTemplate = .annual,
        habit: HabitSnapshot? = nil,
        year: Int? = nil,
        journalDay: Int = 0
    ) {
        self.store = store
        _template = State(initialValue: initialTemplate)
        _habit = State(initialValue: habit ?? store.habits.first)
        self.year = year ?? Fmt.calendar.component(.year, from: store.referenceDate)
        self.journalDay = journalDay
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack {
                    Text("海报")
                        .font(.dsDate)
                        .foregroundStyle(theme.textPrimary)
                    Spacer()
                    GlassIconButton(symbol: "xmark", label: "关闭") { dismiss() }
                }
                .padding(.horizontal, Space.l)

                // 实时海报预览（按真实 360pt 逻辑画布等比缩放，保证所见即所得，绝不裁切边缘）
                HStack {
                    Spacer()
                    let logical = ratio.logicalSize
                    let scale = previewWidth / logical.width
                    PosterCanvasView(
                        store: store,
                        template: template,
                        ratio: ratio,
                        habit: habit,
                        year: year,
                        journalDay: journalDay,
                        showSeal: showSeal
                    )
                    .frame(width: logical.width, height: logical.height)
                    .scaleEffect(scale)
                    .frame(width: previewWidth, height: previewWidth / ratio.aspectRatio)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
                            .strokeBorder(theme.hairline, lineWidth: 0.75)
                    }
                    .animation(Motion.settle, value: ratio)
                    .animation(Motion.settle, value: template)
                    Spacer()
                }
                .padding(.horizontal, Space.l)

                // 模板选择
                VStack(alignment: .leading, spacing: Space.s) {
                    MicroLabel("版式")
                    HStack(spacing: Space.s) {
                        ForEach(PosterTemplate.allCases) { t in
                            Button {
                                Haptics.shared.play(.tick)
                                withAnimation(Motion.settle) { template = t }
                                regenerateShareFile()
                            } label: {
                                VStack(spacing: 2) {
                                    Text(t.rawValue)
                                        .font(.dsSection)
                                    Text(t.subtitle)
                                        .font(.dsMicro)
                                }
                                .foregroundStyle(template == t ? theme.textPrimary : theme.textTertiary)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .overlay {
                                    RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
                                        .strokeBorder(template == t ? theme.textPrimary : theme.hairline,
                                                      lineWidth: template == t ? 1 : 0.5)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, Space.l)

                // 比例与印章
                HStack(spacing: Space.s) {
                    ForEach(PosterRatio.allCases) { r in
                        Button {
                            Haptics.shared.play(.tick)
                            withAnimation(Motion.settle) { ratio = r }
                            regenerateShareFile()
                        } label: {
                            Text(r.rawValue)
                                .font(.dsCaption.weight(ratio == r ? .semibold : .regular))
                                .foregroundStyle(ratio == r ? theme.textPrimary : theme.textTertiary)
                                .padding(.horizontal, 14)
                                .frame(height: 32)
                                .overlay {
                                    Capsule().strokeBorder(ratio == r ? theme.textPrimary : theme.hairline,
                                                           lineWidth: ratio == r ? 1 : 0.5)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button {
                        Haptics.shared.play(.tick)
                        withAnimation(Motion.settle) { showSeal.toggle() }
                        regenerateShareFile()
                    } label: {
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(showSeal ? Color.dsGold : theme.heatEmpty)
                                .frame(width: 10, height: 10)
                            Text("印章")
                                .font(.dsCaption)
                                .foregroundStyle(showSeal ? theme.textPrimary : theme.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, Space.l)

                // 习惯选择（在「砌」「数」模式下切换）
                if template != .journal && !store.habits.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: Space.xs) {
                            if template == .annual {
                                posterHabitChip(title: "整面墙", mineral: nil, active: habit == nil) {
                                    habit = nil
                                    regenerateShareFile()
                                }
                            }
                            ForEach(store.habits) { h in
                                posterHabitChip(title: h.name, mineral: h.mineral, active: habit?.id == h.id) {
                                    habit = h
                                    regenerateShareFile()
                                }
                            }
                        }
                        .padding(.horizontal, Space.l)
                    }
                    .scrollIndicators(.hidden)
                }

                if let savedNotice {
                    Text(savedNotice)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, Space.l)
                }

                // 导出动作
                HStack(spacing: Space.s) {
                    if let url = shareURL {
                        ShareLink(item: url) {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                Text("分享海报")
                            }
                            .font(.dsHabit)
                            .foregroundStyle(theme.canvas)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(theme.textPrimary, in: .capsule)
                        }
                    } else {
                        InkButton(title: "生成并分享", symbol: "square.and.arrow.up") {
                            regenerateShareFile()
                        }
                    }

                    Button {
                        saveToPhotos()
                    } label: {
                        Text("存到相册")
                            .font(.dsHabit)
                            .foregroundStyle(theme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.xl)
            }
            .padding(.top, Space.xl)
        }
        .scrollIndicators(.hidden)
        .background(theme.elevated)
        .presentationDetents([.large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
        .onAppear { regenerateShareFile() }
    }

    private var previewWidth: CGFloat {
        switch ratio {
        case .story: 224
        case .feed: 268
        case .square: 296
        }
    }

    private func posterHabitChip(title: String, mineral: Mineral?, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.shared.play(.tick)
            withAnimation(Motion.settle, action)
        } label: {
            HStack(spacing: 6) {
                if let mineral { Circle().fill(mineral.pigment).frame(width: 7, height: 7) }
                Text(title).font(.dsCaption)
            }
            .foregroundStyle(active ? theme.textPrimary : theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .overlay {
                Capsule().strokeBorder(active ? theme.textPrimary : theme.hairline, lineWidth: active ? 1 : 0.5)
            }
        }
        .buttonStyle(.plain)
    }

    private func renderPosterImage() -> UIImage? {
        let size = ratio.logicalSize
        let content = PosterCanvasView(
            store: store,
            template: template,
            ratio: ratio,
            habit: habit,
            year: year,
            journalDay: journalDay,
            showSeal: showSeal
        )
        .environment(\.theme, theme)
        .environment(\.colorScheme, theme.scheme)
        .frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 3 // 输出 1080×1920 / 1080×1350 / 1080×1080
        return renderer.uiImage
    }

    private func regenerateShareFile() {
        guard let img = renderPosterImage(), let data = img.pngData() else { return }
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("riqi-poster-\(template.rawValue)-\(ratio.rawValue).png")
        try? data.write(to: file, options: .atomic)
        shareURL = file
    }

    private func saveToPhotos() {
        guard let img = renderPosterImage() else { return }
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        Haptics.shared.play(.daDum)
        withAnimation(Motion.settle) {
            savedNotice = "已存入相册。"
        }
    }
}

/// 纯海报画布视图（不含交互控件，供预览、ImageRenderer @3x 导出与 SnapshotHarness 共用）。
struct PosterCanvasView: View {
    let store: HabitStore
    let template: PosterTemplate
    let ratio: PosterRatio
    let habit: HabitSnapshot?
    let year: Int
    let journalDay: Int
    let showSeal: Bool

    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let bottomSafe = max(36, h * 0.11) // 等比对应 @3x 下 ≥ 120px 底部安全区

            ZStack {
                canvasBackground

                Group {
                    switch template {
                    case .annual:
                        annualLayout(width: w, bottomSafe: bottomSafe)
                    case .number:
                        numberLayout(width: w, bottomSafe: bottomSafe)
                    case .journal:
                        journalLayout(width: w, height: h, bottomSafe: bottomSafe)
                    }
                }

                // 3% 纸张颗粒质感（设计指南 §10.3）
                PaperGrain(opacity: 0.035)
            }
            .frame(width: w, height: h)
        }
    }

    @ViewBuilder
    private var canvasBackground: some View {
        if template == .number, let habit {
            ZStack {
                theme.canvas
                habit.mineral.color.opacity(0.10)
            }
        } else {
            theme.canvas
        }
    }

    // MARK: - 「砌」年度画卷

    private func annualLayout(width: CGFloat, bottomSafe: CGFloat) -> some View {
        let targetHabit = habit
        let totalDays = targetHabit.map { store.totalCompletedDays(of: $0, inYear: year) }
            ?? store.builtCount(inYear: year)
        let titleText = targetHabit.map { "\(year)，我\($0.name)了 \(totalDays) 天" }
            ?? "\(year)，我砌下了 \(totalDays) 块砖"
        let bestStreak = targetHabit?.bestStreak ?? (store.habits.map(\.bestStreak).max() ?? 0)
        let perfectDays = store.perfectCount(inYear: year)
        let focusMins = targetHabit.map { store.totalFocusMinutes(of: $0) }
            ?? store.habits.reduce(0) { $0 + store.totalFocusMinutes(of: $1) }
        let cells = targetHabit.map { store.history(of: $0, days: 364) }
            ?? combinedWallMosaicCells(days: 364)
        let mineral = targetHabit?.mineral ?? .celadon
        let cols: CGFloat = 53
        let gap: CGFloat = 1.4
        let tile = max(3.6, min(6.2, (width - 52 - (cols - 1) * gap) / cols))

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(String(year))
                    .font(.dsMicro)
                    .tracking(2.0)
                    .foregroundStyle(theme.textTertiary)
                Text(titleText)
                    .font(.dsSerif(size: 22, weight: .semibold, optical: .display))
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 18)

            // 中央全年 52 周马赛克画卷
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("一月").font(.system(size: 8, weight: .semibold)).foregroundStyle(theme.textTertiary)
                    Spacer()
                    Text("四月").font(.system(size: 8, weight: .semibold)).foregroundStyle(theme.textTertiary)
                    Spacer()
                    Text("七月").font(.system(size: 8, weight: .semibold)).foregroundStyle(theme.textTertiary)
                    Spacer()
                    Text("十月").font(.system(size: 8, weight: .semibold)).foregroundStyle(theme.textTertiary)
                    Spacer()
                }
                HStack {
                    Spacer(minLength: 0)
                    HabitMosaic(cells: cells, mineral: mineral, tile: tile, gap: gap)
                    Spacer(minLength: 0)
                }
            }

            Spacer(minLength: 20)

            Hairline()
                .padding(.bottom, 14)

            HStack(alignment: .center) {
                HStack(spacing: 22) {
                    posterStat("最长连续", "\(bestStreak)", "天")
                    posterStat("完整之日", "\(perfectDays)", "天")
                    if focusMins > 0 {
                        posterStat("专注时长", "\(focusMins)", "分")
                    } else {
                        posterStat("累计完成", "\(totalDays)", "天")
                    }
                }
                Spacer()
                if showSeal { goldSeal }
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 30)
        .padding(.bottom, bottomSafe)
    }

    // MARK: - 「数」极简大数字

    private func numberLayout(width: CGFloat, bottomSafe: CGFloat) -> some View {
        let target = habit ?? store.habits.first
        let value = target.map { $0.kind.isAbstain ? store.abstainDays($0) : max($0.streak, $0.bestStreak) }
            ?? store.builtCount
        let label = target.map { "天 · \($0.name)" } ?? "块砖 · \(year)"
        let fontSize = min(132, width * 0.36)

        return VStack(spacing: 0) {
            Spacer()
            Text("\(value)")
                .font(.dsSerif(size: fontSize, weight: .regular, optical: .display, monospacedDigits: true))
                .tracking(-3)
                .foregroundStyle(theme.textPrimary)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(label)
                .font(.dsSerif(size: 16, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
                .padding(.top, 4)
            Spacer()
            HStack {
                Text(Fmt.yearMonthDay(store.referenceDate))
                    .font(.dsMicro)
                    .foregroundStyle(theme.textTertiary)
                Spacer()
                if showSeal { goldSeal }
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 28)
        .padding(.bottom, bottomSafe)
    }

    // MARK: - 「记」手账页

    private func journalLayout(width: CGFloat, height: CGFloat, bottomSafe: CGFloat) -> some View {
        let note = store.note(for: journalDay)
        let date = Fmt.date(offset: journalDay, from: store.referenceDate)
        let completed = store.tracked(on: journalDay).filter { store.fraction($0, day: journalDay) >= 1 }
        let excerpt = note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "安静地走过这一天，把每一件小事砌进时间里。"
            : note.text

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Fmt.monthDay(date))
                        .font(.dsSerif(size: 24, weight: .semibold, optical: .display))
                        .foregroundStyle(theme.textPrimary)
                    Text(Fmt.weekday(date))
                        .font(.dsMicro)
                        .foregroundStyle(theme.textTertiary)
                }
                Spacer()
                DayBrick(
                    layers: store.layers(day: journalDay),
                    isPerfect: store.isPerfect(day: journalDay),
                    isRepaired: store.isRepaired(day: journalDay),
                    cornerRadius: 6
                )
                .frame(width: 30, height: 38)
            }

            if let data = note.photoData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: max(110, height * 0.34))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                            .strokeBorder(theme.hairline, lineWidth: 0.5)
                    }
            } else {
                KintsugiSeam(seed: 7)
                    .stroke(Color.dsGold.opacity(0.75), lineWidth: 1)
                    .frame(height: 6)
            }

            HStack(alignment: .top, spacing: 12) {
                if note.photoData == nil {
                    Rectangle()
                        .fill(Color.dsGold.opacity(0.6))
                        .frame(width: 1.5)
                }
                Text(excerpt)
                    .font(.dsSerif(size: note.photoData == nil ? 17 : 14, weight: .medium).italic())
                    .lineSpacing(note.photoData == nil ? 10 : 6)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(note.photoData == nil ? 8 : 5)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, note.photoData == nil ? 8 : 0)

            Spacer(minLength: 8)

            HStack(alignment: .center) {
                HStack(spacing: 8) {
                    ForEach(completed.prefix(6)) { h in
                        Image(systemName: h.symbol)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(h.mineral.pigment)
                            .frame(width: 24, height: 24)
                            .background(h.mineral.pigment.opacity(0.15),
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                Spacer()
                if showSeal { goldSeal }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .padding(.bottom, bottomSafe)
    }

    // MARK: - Helpers

    private func posterStat(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(label)
                .font(.dsSerif(size: 9, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(theme.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.dsSerif(size: 18, weight: .semibold, monospacedDigits: true))
                    .foregroundStyle(theme.textPrimary)
                Text(unit)
                    .font(.dsSerif(size: 10, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }

    /// 金缮方形小印章「日砌」（设计指南 §2.3 & §10.2）。
    private var goldSeal: some View {
        VStack(spacing: -1) {
            Text("日")
            Text("砌")
        }
        .font(.dsSerif(size: 9, weight: .semibold))
        .foregroundStyle(Color.dsGold)
        .frame(width: 24, height: 24)
        .overlay {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.dsGold, lineWidth: 1)
        }
    }

    private func combinedWallMosaicCells(days: Int = 364) -> [MosaicCell] {
        let start = -(days - 1)
        let lead = Fmt.mondayIndex(Fmt.date(offset: start, from: store.referenceDate))
        var cells = Array(repeating: MosaicCell(.blank), count: lead)
        for d in start...0 {
            if store.isGlobalRest(day: d) {
                cells.append(MosaicCell(.resting))
            } else {
                let t = store.tracked(on: d)
                let avg = t.isEmpty ? 0 : t.reduce(0.0) { $0 + store.fraction($1, day: d) } / Double(t.count)
                cells.append(MosaicCell(.value(avg), repaired: store.isRepaired(day: d)))
            }
        }
        while cells.count % 7 != 0 { cells.append(MosaicCell(.future)) }
        return cells
    }
}
