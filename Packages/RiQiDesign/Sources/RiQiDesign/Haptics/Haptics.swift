import CoreHaptics
import Foundation

/// 触感词汇表（见设计指南 §7）。一次交互只播放一个 Cue。
public enum HapticCue: Sendable {
    /// 按下、步进
    case tick
    /// 普通打卡完成
    case tap
    /// 撤销、破戒记录 —— 低沉、不刺耳
    case thud
    /// 量化 / 清单达成目标
    case daDum
    /// 完美日
    case tiTiTum
    /// 拖拽拾起、长按阈值
    case grip
    /// 拖拽放下
    case drop
    /// 专注计时中每 60s 一次极轻脉动（可关闭，默认关）
    case heartbeat
    /// 量化累加：越接近目标越锐利（0...1）
    case progress(Double)
}

nonisolated public enum HapticStrength: String, CaseIterable, Identifiable, Sendable {
    case soft, standard, off
    public static let storageKey = "riqi.haptics"
    public static let heartbeatStorageKey = "riqi.haptics.heartbeat"
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .soft: "柔和"
        case .standard: "标准"
        case .off: "关闭"
        }
    }
    var scale: Float {
        switch self {
        case .soft: 0.6
        case .standard: 1
        case .off: 0
        }
    }
}

public final class Haptics {
    public static let shared = Haptics()

    private var engine: CHHapticEngine?
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private init() {}

    private var strength: HapticStrength {
        HapticStrength(rawValue: UserDefaults.standard.string(forKey: HapticStrength.storageKey) ?? "") ?? .standard
    }

    public func play(_ cue: HapticCue) {
        let strength = strength
        guard supported, strength != .off else { return }
        do {
            let engine = try ensureEngine()
            let pattern = try CHHapticPattern(events: events(for: cue, k: strength.scale), parameters: [])
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            engine = nil
        }
    }

    private func ensureEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let e = try CHHapticEngine()
        e.isAutoShutdownEnabled = true
        e.playsHapticsOnly = true
        e.resetHandler = { @Sendable [weak self] in
            Task { @MainActor in self?.engine = nil }
        }
        try e.start()
        engine = e
        return e
    }

    private func events(for cue: HapticCue, k: Float) -> [CHHapticEvent] {
        func t(_ time: TimeInterval, _ i: Float, _ s: Float) -> CHHapticEvent {
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, i * k)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: s)
                ],
                relativeTime: time
            )
        }
        switch cue {
        case .tick: return [t(0, 0.45, 0.6)]
        case .tap: return [t(0, 0.7, 0.5)]
        case .thud: return [t(0, 0.5, 0.15)]
        case .daDum: return [t(0, 0.6, 0.4), t(0.09, 0.9, 0.6)]
        case .tiTiTum:
            let tail = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.3 * k),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
                    CHHapticEventParameter(parameterID: .releaseTime, value: 0.25)
                ],
                relativeTime: 0.16,
                duration: 0.25
            )
            return [t(0, 0.4, 0.5), t(0.07, 0.6, 0.5), t(0.14, 1.0, 0.5), tail]
        case .grip: return [t(0, 0.6, 0.8)]
        case .drop: return [t(0, 0.4, 0.3)]
        case .heartbeat: return [t(0, 0.2, 0.1)]
        case .progress(let p):
            let p = Float(max(0, min(1, p)))
            return [t(0, 0.35 + 0.3 * p, 0.3 + 0.5 * p)]
        }
    }
}
