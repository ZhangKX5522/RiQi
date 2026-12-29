import SwiftUI
import RiQiDesign

@main
struct RiQiApp: App {
    init() {
        RiQiFonts.registerIfNeeded()
        #if DEBUG
        SnapshotHarness.runIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .dsThemeRoot()
        }
    }
}
