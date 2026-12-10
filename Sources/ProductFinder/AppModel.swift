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
    enum ViewMode: String { case carousel, list }
    /// One big card at a time, or every result in a list.
    var viewMode: ViewMode {
        didSet { UserDefaults.standard.set(viewMode.rawValue, forKey: "viewMode") }
    }
    var sortOrder: ResultSort = .best {
        didSet { if oldValue != sortOrder { UserDefaults.standard.set(sortOrder.rawValue, forKey: "sortOrder"); selectedIndex = 0 } }
    }
    /// Filters apply to the current search only.
    var filter = ResultFilter() {
        didSet { if oldValue != filter { selectedIndex = 0 } }
    }
    /// "Find it cheaper": the product of a link the user pasted, compared with every shop.
    var linkedProduct: Product?
    /// The page couldn't be read as one product.
    var linkError: String?
    /// The link being read, shown while its page loads.
    var readingLink: URL?
    /// The clipboard probably holds a web link (checked without reading it, so macOS asks nothing).
    var clipboardHasLink = false
    private var checkedPasteboardChange = -1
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
        viewMode = ViewMode(rawValue: d.string(forKey: "viewMode") ?? "") ?? .carousel
        sortOrder = ResultSort(rawValue: d.string(forKey: "sortOrder") ?? "") ?? .best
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

    /// What is shown: the best matches, or every match sorted and filtered as chosen.
    var products: [RankedProduct] {
        guard let result else { return [] }
        var list = ResultOrdering.apply(result, sort: sortOrder, filter: filter)
        // Comparing a pasted link: its product stays first whatever the order.
        if let link = linkedProduct,
           let i = list.firstIndex(where: { x in LinkLookup.sameLink(x.product.url, link.url) || x.offers.contains { LinkLookup.sameLink($0.url, link.url) } }), i > 0 {
            list.insert(list.remove(at: i), at: 0)
        }
        return list
    }
    /// Shops among all matches, for the filter.
    var storesInResults: [String] {
        var seen = Set<String>()
        return (result?.allMatches ?? []).flatMap { [$0.product.store] + $0.offers.map(\.store) }.filter { seen.insert($0).inserted }.sorted()
    }
    var totalMatches: Int { result?.allMatches.count ?? 0 }
    var current: RankedProduct? { products.indices.contains(selectedIndex) ? products[selectedIndex] : nil }

    func search() {
        let text = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let url = LinkLookup.productURL(in: text) {
            findCheaper(url)
            return
        }
        searchTask?.cancel()
        begin(text)
        linkedProduct = nil
        searchTask = Task { await self.run(text, include: nil) }
    }

    /// Reads the product on a shop's page, then searches it everywhere with that listing among the offers.
    func findCheaper(_ url: URL) {
        searchTask?.cancel()
        begin(url.absoluteString)
        linkedProduct = nil
        readingLink = url
        searchTask = Task {
            do {
                let found = try await LinkLookup.find(url)
                guard !Task.isCancelled else { return }
                self.readingLink = nil
                self.linkedProduct = found.product
                self.queryText = found.query
                self.lastSearchedText = found.query
                await self.run(found.query, include: found.product)
            } catch {
                guard !Task.isCancelled else { return }
                self.readingLink = nil
                self.linkError = LinkLookup.message(for: error, url: url)
                self.isSearching = false
            }
        }
    }

    /// The pasteboard's link, read only now that the user asked for it.
    func findCheaperFromClipboard() {
        clipboardHasLink = false
        guard let text = NSPasteboard.general.string(forType: .string) ?? NSPasteboard.general.string(forType: .URL),
              let url = LinkLookup.productURL(in: text) else {
            var denied = false
            if #available(macOS 15.4, *) { denied = NSPasteboard.general.accessBehavior == .alwaysDeny }
            linkError = denied
                ? "ProductFinder isn't allowed to read the clipboard. Paste the link into the search field with ⌘V instead."
                : "The clipboard doesn't hold a product link."
            return
        }
        queryText = url.absoluteString
        findCheaper(url)
    }

    /// Called when the panel opens: does the clipboard hold a new web link? (macOS 15.4+ can tell without
    /// reading it; older systems only by its type.)
    /// Snapshots render a fixed state, whatever the user's clipboard holds.
    var ignoresClipboard = false

    func checkClipboard() {
        let pb = NSPasteboard.general
        guard !ignoresClipboard, pb.changeCount != checkedPasteboardChange else { return }
        checkedPasteboardChange = pb.changeCount
        clipboardHasLink = false
        if #available(macOS 15.4, *) {
            Task {
                let found = (try? await NSPasteboard.general.detectedPatterns(for: [\.probableWebURL])) ?? []
                self.clipboardHasLink = found.contains(\.probableWebURL)
            }
        } else {
            clipboardHasLink = pb.types?.contains(.URL) == true
        }
    }

    func clearLink() {
        linkedProduct = nil
        linkError = nil
    }

    private func begin(_ text: String) {
        isSearching = true
        lastSearchedText = text
        linkError = nil
        result = nil
        filter = ResultFilter()
        selectedIndex = 0
    }

    private func run(_ text: String, include: Product?) async {
        var options = SearchEngine.Options(enabledSources: enabledSources.isEmpty ? Set(SearchEngine.allSourceNames) : enabledSources,
                                           useAppleModel: useAppleModel, maxResults: maxResults)
        if let include { options.include = [include] }
        let focusURL = include?.url
        let r = await engine.search(text, options: options) { partial in
            await MainActor.run {
                guard !Task.isCancelled, self.lastSearchedText == text, self.isSearching else { return }
                self.apply(focusURL.map { LinkLookup.focus(partial, on: $0) } ?? partial)
            }
        }
        guard !Task.isCancelled else { return }
        apply(focusURL.map { LinkLookup.focus(r, on: $0) } ?? r)
        isSearching = false
    }

    /// The result holding the pasted link and the shop that beats it, if any.
    var linkComparison: (offers: Int, cheaper: Offer?)? {
        guard let link = linkedProduct, let r = result,
              let holder = r.allMatches.first(where: { x in x.offers.contains { LinkLookup.sameLink($0.url, link.url) } || LinkLookup.sameLink(x.product.url, link.url) })
        else { return nil }
        let mine = Offer(link).priceRON
        let best = holder.offers.first { $0.priceRON != nil && !LinkLookup.sameLink($0.url, link.url) }
        if let best, let b = best.priceRON, let m = mine, b < m - 0.5 { return (max(holder.shopCount, 1), best) }
        return (max(holder.shopCount, 1), nil)
    }

    /// Shows a (partial or final) result, keeping the product the user is looking at selected.
    private func apply(_ r: SearchResult) {
        let currentID = current?.id
        result = r
        let shown = products
        if let currentID, selectedIndex > 0, let i = shown.firstIndex(where: { $0.id == currentID }) {
            selectedIndex = i            // the product you are looking at stays put while more results arrive
        } else if selectedIndex >= shown.count {
            selectedIndex = 0
        } else if currentID == nil || selectedIndex == 0 {
            selectedIndex = 0
        }
        ImageLoader.shared.prefetch(shown.prefix(4).compactMap(\.product.imageURL))
    }

    func retry() {
        Task {
            await engine.clearCache()
            if let link = linkedProduct { findCheaper(link.url) } else { search() }
        }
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

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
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
