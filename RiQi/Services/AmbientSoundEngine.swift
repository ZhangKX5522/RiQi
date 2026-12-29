import AVFoundation
import CoreAudio
import Foundation
import RiQiCore

/// 纯本地实时 DSP 白噪音合成器（细雨 / 暖噪 / 溪水）。
/// 零音频资源包体积，支持柔和淡入淡出与锁屏后台播放。
final class AmbientSoundEngine {
    static let shared = AmbientSoundEngine()

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private let state = DSPState()
    private(set) var currentSound: AmbientSoundKind = .silent

    private init() {}

    func setSound(_ kind: AmbientSoundKind) {
        currentSound = kind
        if kind == .silent {
            stop()
            return
        }
        state.setKind(kind)
        if engine == nil {
            startEngine()
        }
    }

    func stop() {
        currentSound = .silent
        state.setTargetGain(0)
        let currentEngine = engine
        engine = nil
        sourceNode = nil
        if let currentEngine {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(180))
                currentEngine.stop()
            }
        }
    }

    private func startEngine() {
        configureAudioSession()

        let audioEngine = AVAudioEngine()
        let format = audioEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = format.sampleRate > 0 ? format.sampleRate : 44100.0
        guard let monoFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            return
        }

        let dsp = state
        dsp.setTargetGain(0.28)

        let node = AVAudioSourceNode(format: monoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let buf = abl.first?.mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }
            dsp.fill(buffer: buf, frames: Int(frameCount), sampleRate: sampleRate)
            return noErr
        }

        audioEngine.attach(node)
        audioEngine.connect(node, to: audioEngine.mainMixerNode, format: monoFormat)
        audioEngine.mainMixerNode.outputVolume = 0.75

        do {
            try audioEngine.start()
            engine = audioEngine
            sourceNode = node
        } catch {
            engine = nil
            sourceNode = nil
        }
    }

    private func configureAudioSession() {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        #endif
    }
}

/// 实时音频线程安全状态容器（无锁极简滤波，绝不在音频回调中分配内存）。
private final class DSPState: @unchecked Sendable {
    private var kindRaw: Int32 = 0 // 0=silent, 1=rain, 2=warmNoise, 3=stream
    private var targetGain: Float = 0
    private var gain: Float = 0
    private var rngState: UInt64 = 0x5DEECE66D
    // Pink / Brown filter states
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0
    private var brown: Float = 0
    private var lp1: Float = 0, lp2: Float = 0
    private var lfoPhase: Double = 0
    private var dropEnv: Float = 0

    func setKind(_ kind: AmbientSoundKind) {
        switch kind {
        case .silent: kindRaw = 0
        case .rain: kindRaw = 1
        case .warmNoise: kindRaw = 2
        case .stream: kindRaw = 3
        }
    }

    func setTargetGain(_ value: Float) {
        targetGain = max(0, min(0.5, value))
    }

    private func nextWhite() -> Float {
        rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
        let v = Float((rngState >> 33) & 0x7FFF_FFFF) / Float(0x7FFF_FFFF)
        return v * 2.0 - 1.0
    }

    func fill(buffer: UnsafeMutablePointer<Float>, frames: Int, sampleRate: Double) {
        let mode = kindRaw
        let target = targetGain
        let lfoStep = (2.0 * Double.pi * 0.18) / sampleRate

        for i in 0..<frames {
            gain += (target - gain) * 0.0008
            let white = nextWhite()
            var sample: Float = 0

            switch mode {
            case 1: // 细雨：柔和粉红噪声 + 偶尔极轻雨滴声
                b0 = 0.99765 * b0 + white * 0.0990460
                b1 = 0.96300 * b1 + white * 0.2965164
                b2 = 0.57000 * b2 + white * 1.0526913
                let pink = (b0 + b1 + b2 + white * 0.1848) * 0.11
                if abs(white) > 0.9992 { dropEnv = 0.35 }
                dropEnv *= 0.996
                lp1 = lp1 * 0.72 + (pink + white * dropEnv * 0.25) * 0.28
                sample = lp1

            case 2: // 暖噪：平滑布朗噪声，如纸墨微风
                brown = (brown + white * 0.028) * 0.992
                brown = max(-1, min(1, brown))
                lp1 = lp1 * 0.85 + brown * 0.15
                sample = lp1 * 1.4

            case 3: // 溪水：低频调制流动水声
                lfoPhase += lfoStep
                if lfoPhase > 2.0 * Double.pi { lfoPhase -= 2.0 * Double.pi }
                let mod = Float(0.65 + 0.35 * sin(lfoPhase))
                b0 = 0.99 * b0 + white * 0.08
                lp1 = lp1 * 0.82 + b0 * 0.18
                lp2 = lp2 * 0.94 + lp1 * 0.06
                sample = (lp1 - lp2 * 0.55) * mod * 1.6

            default:
                sample = 0
            }

            buffer[i] = max(-0.85, min(0.85, sample * gain))
        }
    }
}
