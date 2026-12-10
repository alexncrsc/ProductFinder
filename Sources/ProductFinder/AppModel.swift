import AppKit
import Observation
import ProductFinderCore
import ServiceManagement

@MainActor
@Observable
final class AppModel {
    var queryText = ""
    var isSearching = false
    var result: SearchResult?
    var selectedIndex = 0
    var lastSearchedText = ""

    // Settings (persisted)
    /// Stored as the *disabled* set, so sources added in later versions start switched on.
    var enabledSources: Set<String> {
        didSet {
            let off = Set(SearchEngine.allSourceNames).subtracting(enabledSources)
            UserDefaults.standard.set(Array(off), forKey: "disabledSources")
        }
    }
    var useAppleModel: Bool {
        didSet { UserDefaults.standard.set(useAppleModel, forKey: "useAppleModel") }
    }
    var maxResults: Int {
        didSet { UserDefaults.standard.set(maxResults, forKey: "maxResults") }
    }
    var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    var launchAtLoginError: String?

    let appleModelStatus = AppleQueryInterpreter.availabilityDescription
    let appleModelAvailable = AppleQueryInterpreter.isAvailable

    private let engine = SearchEngine()
    private var searchTask: Task<Void, Never>?

    init() {
        let d = UserDefaults.standard
        let off = Set(d.stringArray(forKey: "disabledSources") ?? [])
        let on = Set(SearchEngine.allSourceNames).subtracting(off)
        enabledSources = on.isEmpty ? Set(SearchEngine.allSourceNames) : on
        useAppleModel = d.object(forKey: "useAppleModel") as? Bool ?? true
        maxResults = d.object(forKey: "maxResults") as? Int ?? 10
        enableLaunchAtLoginOnFirstRun()
        Task.detached(priority: .utility) { await ExchangeRates.shared.refresh() }
    }

    /// First run of the installed app: start automatically with the Mac (can be turned off in Settings).
    private func enableLaunchAtLoginOnFirstRun() {
        let d = UserDefaults.standard
        guard Bundle.main.bundlePath.hasSuffix(".app"), !d.bool(forKey: "loginItemConfigured") else { return }
        d.set(true, forKey: "loginItemConfigured")
        if SMAppService.mainApp.status != .enabled { setLaunchAtLogin(true) }
    }

    var products: [RankedProduct] { result?.products ?? [] }
    var current: RankedProduct? { products.indices.contains(selectedIndex) ? products[selectedIndex] : nil }

    func search() {
        let text = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searchTask?.cancel()
        isSearching = true
        lastSearchedText = text
        let options = SearchEngine.Options(enabledSources: enabledSources.isEmpty ? Set(SearchEngine.allSourceNames) : enabledSources,
                                           useAppleModel: useAppleModel, maxResults: maxResults)
        result = nil
        selectedIndex = 0
        searchTask = Task { [engine] in
            let r = await engine.search(text, options: options) { partial in
                await MainActor.run {
                    guard !Task.isCancelled, self.lastSearchedText == text, self.isSearching else { return }
                    self.apply(partial)
                }
            }
            guard !Task.isCancelled else { return }
            self.apply(r)
            self.isSearching = false
        }
    }

    /// Shows a (partial or final) result, keeping the product the user is looking at selected.
    private func apply(_ r: SearchResult) {
        let currentID = current?.id
        result = r
        if let currentID, selectedIndex > 0, let i = r.products.firstIndex(where: { $0.id == currentID }) {
            selectedIndex = i
        } else if selectedIndex > 0, selectedIndex >= r.products.count {
            selectedIndex = 0
        } else if currentID != nil && selectedIndex > 0 {
            // keep position
        } else {
            selectedIndex = 0
        }
        ImageLoader.shared.prefetch(r.products.prefix(4).compactMap(\.product.imageURL))
    }

    func retry() {
        Task { await engine.clearCache(); search() }
    }

    func next() {
        guard !products.isEmpty else { return }
        selectedIndex = (selectedIndex + 1) % products.count
        prefetchAround()
    }

    func previous() {
        guard !products.isEmpty else { return }
        selectedIndex = (selectedIndex - 1 + products.count) % products.count
        prefetchAround()
    }

    func select(_ i: Int) {
        guard products.indices.contains(i) else { return }
        selectedIndex = i
        prefetchAround()
    }

    private func prefetchAround() {
        let urls = [selectedIndex + 1, selectedIndex + 2].compactMap { products.indices.contains($0) ? products[$0].product.imageURL : nil }
        ImageLoader.shared.prefetch(urls)
    }

    func open(_ p: Product) {
        NSWorkspace.shared.open(p.url)
    }

    func copyLink(_ p: Product) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(p.url.absoluteString, forType: .string)
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "Could not change: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
