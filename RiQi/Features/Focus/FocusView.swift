import SwiftUI
import RiQiCore
import RiQiDesign

/// 专注 · 两款精雕表盘：流墨（默认）与日晷。
/// 支持倒计时 / 正计时 / 番茄钟、自定义时长、本地 DSP 白噪音、60 秒心跳触感，以及灵动岛 Live Activity。
struct FocusView: View {
    enum Dial: String, CaseIterable { case ink = "流墨", sundial = "日晷" }

    @Bindable var store: HabitStore
    @State var habit: HabitSnapshot?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @AppStorage(HapticStrength.heartbeatStorageKey) private var heartbeatEnabled = false

    @State private var dial: Dial = .ink
    @State private var mode: FocusModeKind = .pomodoro
    @State private var durationMinutes: Int = 25
    @State private var sound: AmbientSoundKind = .silent
    @State private var anchor: Date?
    @State private var banked: TimeInterval = 0
    @State private var didAutoComplete = false
    @State private var lastHeartbeatMinute = 0

    private let presets = [5, 10, 15, 25, 45, 60]

    private var mineral: Mineral { habit?.mineral ?? .graphite }
    private var running: Bool { anchor != nil }
    private var targetSeconds: TimeInterval {
        mode == .stopwatch ? 60 * 60 : TimeInterval(max(1, durationMinutes) * 60)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = currentElapsed(at: context.date)
            let progress = min(1, elapsed / targetSeconds)
            let remaining = max(0, targetSeconds - elapsed)
            let text = mode == .stopwatch ? Fmt.clock(elapsed) : Fmt.clock(remaining)
            let caption = habit.map { "\($0.name) · \(mode.title)" } ?? mode.title

            ZStack {
                theme.canvas.ignoresSafeArea()
                switch dial {
                case .ink:
                    InkRiseClock(level: progress, timeText: text, caption: caption, mineral: mineral)
                        .ignoresSafeArea()
                        .animation(Motion.drift, value: progress)
                case .sundial:
                    SundialClock(remaining: 1 - progress, timeText: text, caption: caption, mineral: mineral)
                        .padding(Space.xl)
                        .animation(Motion.drift, value: progress)
                }
                chrome(elapsed: elapsed)
            }
            .onChange(of: Int(elapsed)) { _, sec in
                handleTick(elapsedSeconds: sec)
            }
        }
        .transition(.opacity)
        .onAppear {
            if let h = habit, h.name.contains("冥想") {
                mode = .countdown
                durationMinutes = 10
            }
        }
        .onDisappear {
            AmbientSoundEngine.shared.stop()
            if !running {
                LiveActivityController.shared.end(
                    finalElapsed: Int(banked),
                    targetSeconds: Int(targetSeconds),
                    modeTitle: mode.title
                )
            }
        }
    }

    private func currentElapsed(at date: Date) -> TimeInterval {
        let raw = banked + (anchor.map { date.timeIntervalSince($0) } ?? 0)
        return mode == .stopwatch ? raw : min(targetSeconds, raw)
    }

    private func handleTick(elapsedSeconds: Int) {
        guard running else { return }

        // 每 60 秒一次极轻心跳触感（默认关，设计指南 §7.1）
        if heartbeatEnabled && elapsedSeconds > 0 {
            let minute = elapsedSeconds / 60
            if minute > lastHeartbeatMinute {
                lastHeartbeatMinute = minute
                Haptics.shared.play(.heartbeat)
            }
        }

        // 倒计时 / 番茄自然抵达 00:00
        if mode != .stopwatch && elapsedSeconds >= Int(targetSeconds) && !didAutoComplete {
            didAutoComplete = true
            banked = targetSeconds
            anchor = nil
            AmbientSoundEngine.shared.stop()
            LiveActivityController.shared.end(
                finalElapsed: Int(targetSeconds),
                targetSeconds: Int(targetSeconds),
                modeTitle: mode.title
            )
            store.completeFromFocus(habit, durationSeconds: Int(targetSeconds), mode: mode)
            Haptics.shared.play(.daDum)
        }
    }

    private func chrome(elapsed: TimeInterval) -> some View {
        VStack(spacing: Space.l) {
            HStack {
                GlassIconButton(symbol: "chevron.down", label: "收起") {
                    AmbientSoundEngine.shared.stop()
                    dismiss()
                }
                Spacer()
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        soundPicker
                        dialPicker
                    }
                }
            }
            .padding(.horizontal, Space.l)

            modePicker

            if !running && banked == 0 && mode != .stopwatch {
                durationPicker
            }

            if didAutoComplete {
                HStack(spacing: 6) {
                    Circle().fill(Color.dsGold).frame(width: 5, height: 5)
                    Text("这段专注已记入今天。")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textPrimary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .transition(.opacity.combined(with: .scale))
            }

            Spacer()

            if !running && banked == 0 { habitPicker }
            controls(elapsed: elapsed).padding(.bottom, Space.l)
        }
    }

    private var soundPicker: some View {
        Menu {
            ForEach(AmbientSoundKind.allCases) { kind in
                Button {
                    Haptics.shared.play(.tick)
                    sound = kind
                    if running { AmbientSoundEngine.shared.setSound(kind) }
                } label: {
                    Label(kind.title, systemImage: kind.symbol)
                }
            }
        } label: {
            Image(systemName: sound.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(sound == .silent ? theme.textSecondary : theme.textPrimary)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .accessibilityLabel("白噪音：\(sound.title)")
    }

    private var dialPicker: some View {
        HStack(spacing: 0) {
            ForEach(Dial.allCases, id: \.self) { d in
                Button {
                    Haptics.shared.play(.tick)
                    withAnimation(Motion.settle) { dial = d }
                } label: {
                    Text(d.rawValue)
                        .font(.dsCaption.weight(.medium))
                        .foregroundStyle(dial == d ? theme.textPrimary : theme.textTertiary)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .glassEffect(.regular, in: .capsule)
    }

    private var modePicker: some View {
        HStack(spacing: Space.l) {
            ForEach(FocusModeKind.allCases) { m in
                Button {
                    guard !running else { return }
                    Haptics.shared.play(.tick)
                    withAnimation(Motion.settle) {
                        mode = m
                        banked = 0
                        didAutoComplete = false
                        if m == .pomodoro { durationMinutes = 25 }
                        else if m == .countdown { durationMinutes = 10 }
                    }
                } label: {
                    Text(m.title)
                        .font(.dsCaption)
                        .foregroundStyle(mode == m ? theme.textPrimary : theme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .opacity(running ? 0.3 : 1)
    }

    private var durationPicker: some View {
        HStack(spacing: Space.xs) {
            ForEach(presets, id: \.self) { minVal in
                Button {
                    Haptics.shared.play(.tick)
                    withAnimation(Motion.settle) { durationMinutes = minVal }
                } label: {
                    Text("\(minVal)分")
                        .font(.dsMicro)
                        .foregroundStyle(durationMinutes == minVal ? theme.textPrimary : theme.textTertiary)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .overlay {
                            Capsule().strokeBorder(
                                durationMinutes == minVal ? theme.textPrimary : theme.hairline,
                                lineWidth: durationMinutes == minVal ? 1 : 0.5
                            )
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var habitPicker: some View {
        let candidates = store.habits.filter { !$0.kind.isAbstain && !$0.isResting }
        return ScrollView(.horizontal) {
            HStack(spacing: Space.xs) {
                ForEach(candidates) { h in
                    Button {
                        Haptics.shared.play(.tick)
                        withAnimation(Motion.settle) { habit = h }
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(h.mineral.pigment).frame(width: 8, height: 8)
                            Text(h.name).font(.dsCaption)
                        }
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .overlay {
                            Capsule().strokeBorder(habit?.id == h.id ? theme.textPrimary : theme.hairline,
                                                   lineWidth: habit?.id == h.id ? 1 : 0.5)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Space.l)
        }
        .scrollIndicators(.hidden)
    }

    private func controls(elapsed: TimeInterval) -> some View {
        GlassEffectContainer(spacing: 20) {
            HStack(spacing: 20) {
                Button {
                    Haptics.shared.play(.thud)
                    AmbientSoundEngine.shared.stop()
                    LiveActivityController.shared.end(
                        finalElapsed: Int(elapsed),
                        targetSeconds: Int(targetSeconds),
                        modeTitle: mode.title
                    )
                    withAnimation(Motion.settle) {
                        anchor = nil
                        banked = 0
                        didAutoComplete = false
                        lastHeartbeatMinute = 0
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("重置")

                Button(action: toggle) {
                    Image(systemName: running ? "pause.fill" : "play.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(theme.canvas)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 80, height: 80)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(theme.textPrimary).interactive(), in: .circle)
                .accessibilityLabel(running ? "暂停" : "开始")

                Button { finish(elapsed: elapsed) } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("完成并计入习惯")
            }
        }
    }

    private func toggle() {
        Haptics.shared.play(.tap)
        if let a = anchor {
            banked += Date.now.timeIntervalSince(a)
            anchor = nil
            AmbientSoundEngine.shared.stop()
            LiveActivityController.shared.update(
                mode: mode,
                targetSeconds: Int(targetSeconds),
                elapsedSeconds: Int(banked),
                isPaused: true
            )
        } else {
            if didAutoComplete {
                banked = 0
                didAutoComplete = false
            }
            anchor = .now
            if sound != .silent {
                AmbientSoundEngine.shared.setSound(sound)
            }
            if banked == 0 {
                LiveActivityController.shared.start(
                    habit: habit,
                    mode: mode,
                    targetSeconds: Int(targetSeconds),
                    elapsedSeconds: 0
                )
            } else {
                LiveActivityController.shared.update(
                    mode: mode,
                    targetSeconds: Int(targetSeconds),
                    elapsedSeconds: Int(banked),
                    isPaused: false
                )
            }
        }
    }

    private func finish(elapsed: TimeInterval) {
        AmbientSoundEngine.shared.stop()
        LiveActivityController.shared.end(
            finalElapsed: Int(elapsed),
            targetSeconds: Int(targetSeconds),
            modeTitle: mode.title
        )
        if !didAutoComplete && elapsed >= 5 {
            store.completeFromFocus(habit, durationSeconds: Int(elapsed), mode: mode)
        }
        Haptics.shared.play(.daDum)
        dismiss()
    }
}
