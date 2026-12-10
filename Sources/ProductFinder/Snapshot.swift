import AppKit
import SwiftUI
import ProductFinderCore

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
        let list = rest.contains("--list")
        let offers = rest.contains("--offers")          // the shop price list of the shown product
        let clipboardChip = rest.contains("--chip")     // the "Link copied" chip, as on a panel open
        let sort = rest.firstIndex(of: "--sort").flatMap { j in rest.indices.contains(j + 1) ? ResultSort(rawValue: rest[j + 1]) : nil }

        NSApplication.shared.setActivationPolicy(.accessory)
        let model = AppModel()
        model.ignoresClipboard = true
        Task { @MainActor in
            if !query.isEmpty {
                model.queryText = query
                model.search()
                while model.isSearching { try? await Task.sleep(for: .milliseconds(100)) }
                model.sortOrder = sort ?? .best
                model.viewMode = list ? .list : .carousel
                for _ in 0..<nextCount { model.next() }
                // Give images time to load.
                for _ in 0..<60 {
                    if let u = model.current?.product.imageURL, ImageLoader.shared.cached(u) != nil { break }
                    try? await Task.sleep(for: .milliseconds(100))
                }
                for p in model.products { if let u = p.product.imageURL { _ = await ImageLoader.shared.load(u) } }
            }
            let host: NSView
            if offers, let r = model.current {
                let h = NSHostingView(rootView: OffersList(ranked: r, model: model).background(.regularMaterial))
                h.frame = NSRect(origin: .zero, size: h.fittingSize)
                host = h
            } else {
                if clipboardChip { model.clipboardHasLink = true }
                let h = NSHostingView(rootView: SearchView(model: model, initiallyShowSettings: settings))
                h.frame = NSRect(x: 0, y: 0, width: 440, height: 660)
                host = h
            }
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
