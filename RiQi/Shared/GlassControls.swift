import SwiftUI
import RiQiDesign

/// 悬浮的 Liquid Glass 操作岛 —— 不是 Tab Bar，而是三个动作：
/// 缩放深度 · 砌一块新砖 · 进入专注。中间的「＋」是墨色玻璃，是全 App 唯一的主操作。
struct GlassDock: View {
    var isWall: Bool
    var onDepth: () -> Void
    var onCompose: () -> Void
    var onFocus: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 14) {
                Button(action: onDepth) {
                    Image(systemName: isWall ? "rectangle.split.1x2" : "square.grid.3x3")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(isWall ? "回到今日" : "看整面墙")

                Button(action: onCompose) {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(theme.canvas)
                        .frame(width: 58, height: 58)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(theme.textPrimary).interactive(), in: .circle)
                .accessibilityLabel("新习惯")

                Button(action: onFocus) {
                    Image(systemName: "timer")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("专注")
            }
        }
    }
}

/// 玻璃圆钮（关闭、设置等次要操作）
struct GlassIconButton: View {
    let symbol: String
    var tint: Color?
    let label: String
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint ?? theme.textPrimary)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
    }
}

/// 墨色主按钮（单色主操作）
struct InkButton: View {
    let title: String
    var symbol: String?
    let action: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.dsHabit)
            .foregroundStyle(theme.canvas)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(theme.textPrimary, in: .capsule)
        }
        .buttonStyle(PressableStyle())
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}
