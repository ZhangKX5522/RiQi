import SwiftUI

extension EnvironmentValues {
    /// DEBUG 快照模式：ImageRenderer 无法渲染 ScrollView，此时以静态布局代替。
    @Entry var isSnapshotting = false
}

/// 统一的滚动容器（隐藏滚动条）。快照模式下退化为静态、按锚点对齐并裁切的布局。
struct Scroller<Content: View>: View {
    var anchor: UnitPoint = .top
    @ViewBuilder var content: Content
    @Environment(\.isSnapshotting) private var snapshotting

    var body: some View {
        if snapshotting {
            Color.clear
                .overlay(alignment: anchor == .bottom ? .bottom : .top) {
                    content.fixedSize(horizontal: false, vertical: true)
                }
                .clipped()
        } else {
            ScrollView { content }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(anchor)
        }
    }
}
