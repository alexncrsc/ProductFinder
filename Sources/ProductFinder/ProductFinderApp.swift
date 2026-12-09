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
        MenuBarExtra {
            SearchView(model: model)
        } label: {
            Image(nsImage: Self.menuBarIcon)
                .accessibilityLabel("ProductFinder")
        }
        .menuBarExtraStyle(.window)
    }

    /// Always white, whatever the menu bar or wallpaper (a template image would turn black on light menu bars).
    static let menuBarIcon: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
            .applying(.init(paletteColors: [.white]))
        // Fall back through symbols that exist on every supported macOS: a missing symbol would leave
        // an invisible, empty menu bar item.
        let names = ["sparkle.magnifyingglass", "magnifyingglass", "bag"]
        let image = names.lazy.compactMap { NSImage(systemSymbolName: $0, accessibilityDescription: "ProductFinder")?
            .withSymbolConfiguration(config) }.first ?? NSImage(size: NSSize(width: 16, height: 16))
        image.isTemplate = false
        return image
    }()
}
