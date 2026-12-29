import SwiftUI
import PhotosUI
import RiQiCore
import RiQiDesign

/// 日记 · 一页纸
/// 长按日期或点按今日标题进入。支持轻量文字（New York 衬线）、单张照片附件、
/// 当日地层快捷补录、全天休息标记与「记」手账海报分享。
struct JournalSheet: View {
    @Bindable var store: HabitStore
    let day: Int
    var onShareJournalPoster: ((Int) -> Void)? = nil

    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var photoData: Data? = nil
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showingFullPhoto = false
    @Namespace private var photoZoom

    private var date: Date { Fmt.date(offset: day, from: store.referenceDate) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Fmt.monthDay(date))
                            .font(.dsDisplay)
                            .foregroundStyle(theme.textPrimary)
                        HStack(spacing: 6) {
                            Text(Fmt.weekday(date))
                            if store.isGlobalRest(day: day) {
                                Text("·")
                                Text("休息日")
                                    .foregroundStyle(theme.textPrimary)
                            } else if store.isPerfect(day: day) {
                                Text("·")
                                Circle().fill(Color.dsGold).frame(width: 5, height: 5)
                                Text("完整的一天")
                                    .foregroundStyle(theme.textPrimary)
                            }
                        }
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    HStack(spacing: Space.s) {
                        if let onShareJournalPoster {
                            GlassIconButton(symbol: "square.and.arrow.up", label: "分享手账页") {
                                saveCurrent()
                                onShareJournalPoster(day)
                            }
                        }
                        DayBrick(
                            layers: store.layers(day: day),
                            isPerfect: store.isPerfect(day: day),
                            isRepaired: store.isRepaired(day: day),
                            isResting: store.isGlobalRest(day: day),
                            cornerRadius: 8
                        )
                        .frame(width: 44, height: 56)
                        .padding(.bottom, 6)
                    }
                }

                layersLegend

                restDayRow

                Hairline()

                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("想记下些什么吗？")
                            .font(.dsJournal)
                            .foregroundStyle(theme.textTertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                    }
                    TextEditor(text: $text)
                        .font(.dsJournal)
                        .lineSpacing(8)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(theme.textPrimary)
                        .frame(minHeight: 150)
                }

                photoSection
            }
            .padding(Space.l)
            .padding(.top, Space.s)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(theme.elevated)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(Radius.xl)
        .presentationBackground(theme.elevated)
        .onAppear {
            let note = store.note(for: day)
            text = note.text
            photoData = note.photoData
        }
        .onDisappear { saveCurrent() }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    // 压缩到合理尺寸以保持 iCloud 与本地存储轻盈
                    let compressed = compressPhoto(data)
                    await MainActor.run {
                        Haptics.shared.play(.tap)
                        withAnimation(Motion.settle) { photoData = compressed }
                        saveCurrent()
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showingFullPhoto) {
            if let photoData, let uiImage = UIImage(data: photoData) {
                ZStack(alignment: .topTrailing) {
                    theme.canvas.ignoresSafeArea()
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onTapGesture { showingFullPhoto = false }
                    GlassIconButton(symbol: "xmark", label: "关闭预览") {
                        showingFullPhoto = false
                    }
                    .padding(Space.l)
                }
                .dsThemeRoot()
                .navigationTransition(.zoom(sourceID: "journal-photo", in: photoZoom))
            }
        }
    }

    /// 那天的每一层：点按即可直接补录或调整当日进度。
    private var layersLegend: some View {
        let dayHabits = store.habits.filter { !$0.kind.isAbstain }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(dayHabits) { h in
                let f = store.fraction(h, day: day)
                let resting = store.isResting(h, day: day)
                Button {
                    guard !resting && day <= 0 else { Haptics.shared.play(.thud); return }
                    let outcome = withAnimation(Motion.reward) { store.act(h, day: day) }
                    switch outcome {
                    case .perfectDay: Haptics.shared.play(.tiTiTum)
                    case .goalReached: Haptics.shared.play(.daDum)
                    case .completed: Haptics.shared.play(.tap)
                    case .undone: Haptics.shared.play(.thud)
                    case .progressed(let p): Haptics.shared.play(.progress(p))
                    case .ignored: break
                    }
                } label: {
                    HStack(spacing: Space.s) {
                        Capsule()
                            .fill(resting ? theme.heatEmpty : (f > 0 ? h.mineral.pigment.opacity(Heat.opacity(for: f)) : theme.heatEmpty))
                            .frame(width: 28, height: 6)
                        Text(h.name)
                            .font(.dsCaption)
                            .foregroundStyle(!resting && f >= 1 ? theme.textPrimary : theme.textTertiary)
                        if store.isRepaired(h, day: day) {
                            Text("补")
                                .font(.dsMicro)
                                .foregroundStyle(Color.dsGold)
                        }
                        Spacer()
                        if resting {
                            Text("休息").font(.dsMicro).foregroundStyle(theme.textTertiary)
                        } else if f >= 1 {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(h.mineral.pigment)
                        } else if case .quantity(_, _, let unit) = h.kind, store.raw(h, day: day) > 0 {
                            Text("\(Fmt.number(store.raw(h, day: day))) \(unit)")
                                .font(.dsMicro)
                                .foregroundStyle(theme.textSecondary)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(theme.textTertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var restDayRow: some View {
        let isRest = store.isGlobalRest(day: day)
        return Button {
            Haptics.shared.play(.tick)
            withAnimation(Motion.settle) {
                store.setGlobalRest(day: day, resting: !isRest)
            }
        } label: {
            HStack(spacing: Space.xs) {
                Image(systemName: isRest ? "moon.zzz.fill" : "moon.zzz")
                    .font(.system(size: 13))
                    .foregroundStyle(isRest ? Color.dsGold : theme.textTertiary)
                Text(isRest ? "已记为休息日 · 点击恢复" : "将这一天记为休息日（不计断卡）")
                    .font(.dsCaption)
                    .foregroundStyle(isRest ? theme.textPrimary : theme.textSecondary)
                Spacer()
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var photoSection: some View {
        let secondary = theme.textSecondary
        let hairline = theme.hairline
        if let photoData, let uiImage = UIImage(data: photoData) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 240)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                            .strokeBorder(hairline, lineWidth: 0.5)
                    }
                    .matchedTransitionSource(id: "journal-photo", in: photoZoom)
                    .onTapGesture { showingFullPhoto = true }

                HStack(spacing: Space.m) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Text("换一张")
                            .font(.dsCaption)
                            .foregroundStyle(secondary)
                    }
                    Button("移除照片") {
                        Haptics.shared.play(.thud)
                        withAnimation(Motion.settle) {
                            self.photoData = nil
                            self.selectedPhotoItem = nil
                        }
                        saveCurrent()
                    }
                    .font(.dsCaption)
                    .foregroundStyle(theme.textTertiary)
                    .buttonStyle(.plain)
                }
            }
        } else {
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                HStack(spacing: 8) {
                    Image(systemName: "photo")
                    Text("添一张照片")
                }
                .font(.dsCaption)
                .foregroundStyle(secondary)
                .frame(maxWidth: .infinity, minHeight: 88)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .strokeBorder(hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func saveCurrent() {
        store.saveJournal(day: day, text: text, photoData: photoData)
    }

    private func compressPhoto(_ data: Data) -> Data {
        guard let image = UIImage(data: data) else { return data }
        let maxDim: CGFloat = 1600
        let scale = min(1, maxDim / max(image.size.width, image.size.height))
        let targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: targetSize)) }
        return resized.jpegData(compressionQuality: 0.78) ?? data
    }
}
