import LocalAuthentication
import SwiftUI
import RiQiDesign

/// iOS 原生 Face ID / Touch ID 锁屏帷幕（产品规划 §1：摒弃自建 PIN 锁，改用原生生物识别）。
struct BiometricLockView: View {
    var onUnlocked: () -> Void

    @State private var authError: String? = nil
    @State private var authenticating = false
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.canvas.ignoresSafeArea()
            PaperGrain().ignoresSafeArea()

            VStack(spacing: Space.xl) {
                Spacer()

                // 2×2 砖块母题（「最后一块砖」）
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        brick(Mineral.celadon.pigment.opacity(0.45))
                        brick(Mineral.celadon.pigment.opacity(0.72))
                    }
                    HStack(spacing: 6) {
                        brick(Mineral.celadon.pigment)
                        brick(Color.dsGold)
                    }
                }

                VStack(spacing: Space.xs) {
                    Text("日砌")
                        .font(.dsDisplay)
                        .foregroundStyle(theme.textPrimary)
                    Text("已使用面容或触控锁定")
                        .font(.dsCaption)
                        .foregroundStyle(theme.textSecondary)
                }

                if let authError {
                    Text(authError)
                        .font(.dsCaption)
                        .foregroundStyle(theme.textTertiary)
                }

                Spacer()

                InkButton(title: authenticating ? "验证中…" : "解锁", symbol: "faceid") {
                    authenticate()
                }
                .disabled(authenticating)
                .padding(.horizontal, Space.xxl)
                .padding(.bottom, Space.xxl)
            }
        }
        .onAppear { authenticate() }
    }

    private func brick(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(color)
            .frame(width: 28, height: 28)
    }

    private func authenticate() {
        guard !authenticating else { return }
        authenticating = true
        authError = nil
        let context = LAContext()
        context.localizedCancelTitle = "稍后"
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            authenticating = false
            onUnlocked()
            return
        }

        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "解锁日砌以查看你的记录") { success, evalError in
            Task { @MainActor in
                authenticating = false
                if success {
                    Haptics.shared.play(.tap)
                    onUnlocked()
                } else {
                    Haptics.shared.play(.thud)
                    if let evalError {
                        authError = evalError.localizedDescription
                    }
                }
            }
        }
    }
}
