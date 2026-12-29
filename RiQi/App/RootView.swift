import SwiftUI
import RiQiCore
import RiQiDesign

/// 空间导航：没有 Tab Bar、没有堆叠卡片。
///
/// 日砌只有两个"深度"：
/// - **今日（地层）**：近距离看今天。每个习惯是一条通栏地层，被颜色浸没即完成。
/// - **墙**：拉远看一年。每一天被压缩成一块砖，层层叠叠砌成一面墙。
///
/// 双指捏合在两个深度之间缩放（也可以点底部 Glass Dock 的按钮）。
/// 习惯档案、专注、日记、海报、设置都是从当前深度"放大"进去的浮层，而非平级栏目。
struct RootView: View {
    enum Depth { case today, wall }

    enum SheetRoute: Identifiable {
        case compose
        case settings
        case journal(Int)
        case poster(template: PosterTemplate, habit: HabitSnapshot?, year: Int?, day: Int)

        var id: String {
            switch self {
            case .compose: "compose"
            case .settings: "settings"
            case .journal(let d): "journal-\(d)"
            case .poster(let t, let h, let y, let d): "poster-\(t.rawValue)-\(h?.id.uuidString ?? "all")-\(y ?? 0)-\(d)"
            }
        }
    }

    struct FocusRoute: Identifiable {
        let id = UUID()
        var habit: HabitSnapshot?
    }

    @State private var store: HabitStore
    @State private var depth: Depth = .today
    @State private var sheet: SheetRoute?
    @State private var folio: HabitSnapshot?
    @State private var focus: FocusRoute?
    @State private var isLocked = false
    @GestureState private var pinch: CGFloat = 1
    @Namespace private var zoom

    @AppStorage("riqi.biometricLockEnabled") private var biometricLockEnabled = false
    @Environment(\.theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: HabitStore = HabitStore()) {
        _store = State(initialValue: store)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.canvas.ignoresSafeArea()

            // 保持今日与墙两个深度常驻内存（墙仅 13 个轻量 Canvas），切换深度零视图构建、零滚动锚点跳动，锁定 120fps
            ZStack {
                TodayView(
                    store: store,
                    zoom: zoom,
                    onOpen: { folio = $0 },
                    onSettings: { sheet = .settings },
                    onJournal: { sheet = .journal($0) }
                )
                .opacity(depth == .today ? 1 : 0)
                .scaleEffect(reduceMotion ? 1 : (depth == .today ? 1 : 0.92))
                .allowsHitTesting(depth == .today)
                .accessibilityHidden(depth != .today)

                WallView(
                    store: store,
                    onPickDay: { sheet = .journal($0) },
                    onShareWall: { year, filteredHabit in
                        sheet = .poster(template: .annual, habit: filteredHabit, year: year, day: 0)
                    }
                )
                .opacity(depth == .wall ? 1 : 0)
                .scaleEffect(reduceMotion ? 1 : (depth == .wall ? 1 : 1.06))
                .allowsHitTesting(depth == .wall)
                .accessibilityHidden(depth != .wall)
            }
            .scaleEffect(reduceMotion ? 1 : liveScale)
            .simultaneousGesture(pinchGesture)

            PaperGrain().ignoresSafeArea()

            GlassDock(
                isWall: depth == .wall,
                onDepth: toggleDepth,
                onCompose: { sheet = .compose },
                onFocus: {
                    let candidate = store.tracked.first ?? store.habits.first { !$0.kind.isAbstain }
                    focus = FocusRoute(habit: candidate)
                }
            )
            .padding(.bottom, Space.xs)

            if isLocked {
                BiometricLockView {
                    withAnimation(Motion.settle) { isLocked = false }
                }
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .sheet(item: $sheet) { route in
            Group {
                switch route {
                case .compose:
                    ComposeSheet(store: store)
                case .settings:
                    SettingsSheet(store: store)
                case .journal(let day):
                    JournalSheet(store: store, day: day) { posterDay in
                        sheet = .poster(template: .journal, habit: nil, year: nil, day: posterDay)
                    }
                case .poster(let template, let habit, let year, let day):
                    PosterSheet(store: store, initialTemplate: template, habit: habit, year: year, journalDay: day)
                }
            }
            .dsThemeRoot()
        }
        .fullScreenCover(item: $folio) { habit in
            HabitFolioView(habit: habit, store: store) { posterHabit in
                folio = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(320))
                    sheet = .poster(template: .annual, habit: posterHabit, year: nil, day: 0)
                }
            }
            .dsThemeRoot()
            .navigationTransition(.zoom(sourceID: habit.id, in: zoom))
        }
        .fullScreenCover(item: $focus) { route in
            FocusView(store: store, habit: route.habit)
                .dsThemeRoot()
        }
        .onAppear {
            NotificationManager.shared.configure(store: store)
            LocationAutomationManager.shared.configure(store: store)
            if biometricLockEnabled { isLocked = true }
            #if DEBUG
            applyDebugLaunchArgumentsIfPresent()
            #endif
            Task {
                _ = await HealthSyncManager.shared.syncAll(store: store)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                store.drainPendingWidgetActions()
                store.reload()
                Task { _ = await HealthSyncManager.shared.syncAll(store: store) }
            case .background:
                if biometricLockEnabled { isLocked = true }
            default:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .riqiOpenFocus)) { _ in
            let candidate = store.tracked.first ?? store.habits.first { !$0.kind.isAbstain }
            focus = FocusRoute(habit: candidate)
        }
    }

    private var liveScale: CGFloat {
        switch depth {
        case .today: min(1.04, max(0.86, pinch))
        case .wall: min(1.12, max(0.96, pinch))
        }
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.04)
            .updating($pinch) { value, state, _ in state = value.magnification }
            .onEnded { value in
                if depth == .today, value.magnification < 0.84 { toggleDepth() }
                if depth == .wall, value.magnification > 1.18 { toggleDepth() }
            }
    }

    private func toggleDepth() {
        Haptics.shared.play(.grip)
        let anim: Animation = reduceMotion ? .easeInOut(duration: 0.2) : Motion.settle
        withAnimation(anim) { depth = depth == .today ? .wall : .today }
    }

    #if DEBUG
    /// 仅 DEBUG：支持真机调试时通过 launch arguments 快速直达任意页面与外观，便于逐屏打磨。
    private func applyDebugLaunchArgumentsIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        if let appIdx = args.firstIndex(of: "--debug-appearance"), appIdx + 1 < args.count {
            let val = args[appIdx + 1]
            if Appearance(rawValue: val) != nil {
                UserDefaults.standard.set(val, forKey: Appearance.storageKey)
            }
        }
        if let importIdx = args.firstIndex(of: "--import-documents-file"), importIdx + 1 < args.count {
            let fileName = args[importIdx + 1]
            if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                let fileURL = docs.appendingPathComponent(fileName)
                if let data = try? Data(contentsOf: fileURL) {
                    if args.contains("--clean-leftover-notes") {
                        store.clearLeftoverNotesIfNoHabits()
                    }
                    _ = try? store.importBackupData(data)
                    try? FileManager.default.removeItem(at: fileURL)
                }
            }
        }
        if args.contains("--demo-seed") && store.habits.isEmpty {
            store.loadSampleData()
        }
        guard let idx = args.firstIndex(of: "--debug-screen"), idx + 1 < args.count else { return }
        let target = args[idx + 1]
        if store.habits.isEmpty && target != "today-empty" {
            store.loadSampleData()
        }
        switch target {
        case "today":
            depth = .today
        case "wall":
            depth = .wall
        case "folio":
            folio = store.habits.first
        case "folio-abstain":
            folio = store.habits.first { $0.kind.isAbstain }
        case "focus":
            focus = FocusRoute(habit: store.habits.first)
        case "compose":
            sheet = .compose
        case "journal":
            sheet = .journal(-2)
        case "settings":
            sheet = .settings
        case "poster":
            sheet = .poster(template: .annual, habit: store.habits.first, year: nil, day: -2)
        default:
            break
        }
    }
    #endif
}

#Preview {
    RootView(store: .sampleStore()).dsThemeRoot()
}
