#if DEBUG
import SwiftUI
import RiQiCore
import RiQiDesign

/// 视觉快照工具（仅 DEBUG）。
///
/// 设置环境变量 `RIQI_SNAPSHOT_DIR=/path` 启动 App，会把关键界面以「纸 / 墨 / 夜」三套主题
/// 渲染成 PNG 后退出。用于美学回归检查（Liquid Glass 不会被 ImageRenderer 渲染，属正常）。
enum SnapshotHarness {
    static func runIfRequested() {
        guard let dir = ProcessInfo.processInfo.environment["RIQI_SNAPSHOT_DIR"] else { return }
        let url = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)

        // 固定日期 2026-12-29（星期二），保证每次视觉快照完全可复现
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 29
        comps.hour = 14
        let fixedDate = DayCalendar.calendar.date(from: comps) ?? .now

        let store = HabitStore.sampleStore(referenceDate: fixedDate)
        let perfect = HabitStore.sampleStore(referenceDate: fixedDate)
        for h in perfect.tracked {
            while perfect.fraction(h) < 1 { perfect.act(h) }
        }
        let empty = HabitStore.emptyStore(referenceDate: fixedDate)

        @Namespace var ns

        let themes: [Theme] = [.paper, .ink, .void]
        for theme in themes {
            render(TodayView(store: store, zoom: ns, onOpen: { _ in }, onSettings: {}, onJournal: { _ in }),
                   theme: theme, name: "today-\(theme.id)", to: url)
            render(TodayView(store: perfect, zoom: ns, onOpen: { _ in }, onSettings: {}, onJournal: { _ in }),
                   theme: theme, name: "today-perfect-\(theme.id)", to: url)
            render(WallView(store: store, onPickDay: { _ in }),
                   theme: theme, name: "wall-\(theme.id)", to: url)
            if let meditate = store.habits.first {
                render(HabitFolioView(habit: meditate, store: store, onSharePoster: { _ in }),
                       theme: theme, name: "folio-\(theme.id)", to: url)
            }
            render(InkRiseClock(level: 0.42, timeText: "14:32", caption: "冥想 · 番茄", mineral: .celadon),
                   theme: theme, name: "focus-ink-\(theme.id)", to: url)
            render(SundialClock(remaining: 0.58, timeText: "14:32", caption: "冥想 · 番茄", mineral: .celadon)
                    .padding(32),
                   theme: theme, name: "focus-sundial-\(theme.id)", to: url)
        }

        // 新增关键界面快照：空状态、戒除档案、锁屏帷幕、三款分享海报（含 9:16）
        render(TodayView(store: empty, zoom: ns, onOpen: { _ in }, onSettings: {}, onJournal: { _ in }),
               theme: .paper, name: "today-empty-paper", to: url)
        if let abstain = store.habits.first(where: { $0.kind.isAbstain }) {
            render(HabitFolioView(habit: abstain, store: store, onSharePoster: { _ in }),
                   theme: .paper, name: "folio-abstain-paper", to: url)
        }
        render(PosterCanvasView(store: store, template: .annual, ratio: .feed, habit: store.habits.first,
                                year: 2026, journalDay: -2, showSeal: true),
               theme: .paper, name: "poster-annual-paper", to: url, size: CGSize(width: 360, height: 450))
        render(PosterCanvasView(store: store, template: .annual, ratio: .story, habit: nil,
                                year: 2026, journalDay: -2, showSeal: true),
               theme: .paper, name: "poster-annual-9x16-paper", to: url, size: CGSize(width: 360, height: 640))
        render(PosterCanvasView(store: store, template: .number, ratio: .square, habit: store.habits.first,
                                year: 2026, journalDay: -2, showSeal: true),
               theme: .ink, name: "poster-number-ink", to: url, size: CGSize(width: 360, height: 360))
        render(PosterCanvasView(store: store, template: .journal, ratio: .feed, habit: nil,
                                year: 2026, journalDay: -2, showSeal: true),
               theme: .paper, name: "poster-journal-paper", to: url, size: CGSize(width: 360, height: 450))
        exit(0)
    }

    private static func render<V: View>(
        _ view: V,
        theme: Theme,
        name: String,
        to dir: URL,
        size: CGSize = CGSize(width: 393, height: 852)
    ) {
        let content = ZStack {
            theme.canvas
            view
            PaperGrain()
        }
        .environment(\.theme, theme)
        .environment(\.colorScheme, theme.scheme)
        .environment(\.isSnapshotting, true)
        .frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else { return }
        try? data.write(to: dir.appendingPathComponent("\(name).png"))
    }
}
#endif
