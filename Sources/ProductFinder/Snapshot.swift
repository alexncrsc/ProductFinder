import AppKit
import SwiftUI

/// Developer tool: `ProductFinder --snapshot out.png "query" [--next N] [--settings]` runs a real search and
/// renders the panel to a PNG (no menu bar interaction needed). Used to check the UI.
@MainActor
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), args.count > i + 1 else { return }
        let out = args[i + 1]
        let rest = args.dropFirst(i + 2)
        let query = rest.first { !$0.hasPrefix("--") && Int($0) == nil } ?? ""
        let nextCount = rest.firstIndex(of: "--next").flatMap { j in rest.indices.contains(j + 1) ? Int(rest[j + 1]) : nil } ?? 0
        let settings = rest.contains("--settings")

        NSApplication.shared.setActivationPolicy(.accessory)
        let model = AppModel()
        Task { @MainActor in
            if !query.isEmpty {
                model.queryText = query
                model.search()
                while model.isSearching { try? await Task.sleep(for: .milliseconds(100)) }
                for _ in 0..<nextCount { model.next() }
                // Give images time to load.
                for _ in 0..<60 {
                    if let u = model.current?.product.imageURL, ImageLoader.shared.cached(u) != nil { break }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                for p in model.products { if let u = p.product.imageURL { _ = await ImageLoader.shared.load(u) } }
            }
            let view = SearchView(model: model, initiallyShowSettings: settings)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 440, height: 660)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            window.appearance = NSAppearance(named: .aqua)
            window.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(1200))
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                print("snapshot: \(out)  results=\(model.products.count)")
            }
            exit(0)
        }
        NSApplication.shared.run()
    }
}
