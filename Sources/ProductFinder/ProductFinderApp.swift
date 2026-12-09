import SwiftUI

@main
struct ProductFinderApp: App {
    @State private var model = AppModel()

    init() {
        Snapshot.runIfRequested()
        // Menu bar only: no Dock icon even when run outside the .app bundle (e.g. `swift run`).
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra("ProductFinder", systemImage: "bag.badge.magnifyingglass") {
            SearchView(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
