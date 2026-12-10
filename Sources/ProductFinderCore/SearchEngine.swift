import Foundation

/// Runs all stores in parallel, survives individual failures, ranks the merged results.
public actor SearchEngine {
    public struct Options: Sendable {
        public var enabledSources: Set<String>
        public var useAppleModel: Bool
        public var maxResults: Int
        public var perSourceTimeout: Duration
        /// Products to compare with whatever the shops return (the product of a pasted link).
        public var include: [Product] = []

        public init(enabledSources: Set<String> = Set(SearchEngine.allSourceNames), useAppleModel: Bool = true,
                    maxResults: Int = 10, perSourceTimeout: Duration = .seconds(8)) {
            self.enabledSources = enabledSources
            self.useAppleModel = useAppleModel
            self.maxResults = maxResults
            self.perSourceTimeout = perSourceTimeout
        }
    }

    public static let allSourceNames = ["Web", "eMAG", "CEL.ro", "Auchan"] + SiteSearchProvider.names + ["Amazon"]

    public static var defaultProviders: [any ProductProvider] {
        [WebShopsProvider(), EmagProvider(), CelProvider(), AuchanProvider()] + SiteSearchProvider.all + [AmazonProvider()]
    }

    private let providers: [any ProductProvider]
    private var cache: [String: (date: Date, result: SearchResult)] = [:]
    /// A store that just blocked us is skipped for a while instead of being hammered (and making the user wait).
    private var blockedUntil: [String: Date] = [:]
    private let blockCooldown: TimeInterval = 120
    private let cacheTTL: TimeInterval = 600

    public init(providers: [any ProductProvider] = SearchEngine.defaultProviders) {
        self.providers = providers
    }

    /// `onPartial` receives ranked results as soon as the fast stores answered, while slower sources (the web
    /// round) are still running; the returned value is always the complete result.
    public func search(_ raw: String, options: Options = .init(),
                       onPartial: (@Sendable (SearchResult) async -> Void)? = nil) async -> SearchResult {
        let key = raw.lowercased().trimmingCharacters(in: .whitespaces) + "|\(options.enabledSources.sorted())|\(options.useAppleModel)|\(options.maxResults)|\(options.include.map(\.url.absoluteString))"
        if let hit = cache[key], Date().timeIntervalSince(hit.date) < cacheTTL { return hit.result }
        ExchangeRates.shared.refreshInBackgroundIfStale()

        var parsed = QueryParser.parse(raw)
        if options.useAppleModel, AppleQueryInterpreter.shouldInterpret(parsed) {
            parsed = await AppleQueryInterpreter.interpret(parsed)
        }
        let query = parsed

        let (products, statuses) = await fetchAll(query, options: options) { @Sendable partial, partialStatuses in
            guard let onPartial, !partial.isEmpty else { return }
            let o = Ranker(maxResults: options.maxResults, pinned: Set(options.include.map(\.url))).rank(options.include + partial, for: query)
            guard !o.ranked.isEmpty else { return }
            await onPartial(SearchResult(query: query, products: o.ranked, allMatches: o.allMatches, sources: partialStatuses,
                                         sponsoredRemoved: o.sponsoredRemoved, usedAppleModel: query.interpretedByAppleModel,
                                         isPartial: true))
        }
        let outcome = Ranker(maxResults: options.maxResults, pinned: Set(options.include.map(\.url))).rank(options.include + products, for: query)
        let result = SearchResult(query: query, products: outcome.ranked, allMatches: outcome.allMatches, sources: statuses,
                                  sponsoredRemoved: outcome.sponsoredRemoved,
                                  usedAppleModel: query.interpretedByAppleModel)
        // Cache only searches where at least one source worked.
        if statuses.contains(where: { $0.state.isSuccess }) && !Task.isCancelled {
            cache[key] = (Date(), result)
        }
        return result
    }

    public func clearCache() { cache.removeAll() }

    private func fetchAll(_ query: SearchQuery, options: Options,
                          partial: (@Sendable ([Product], [SourceStatus]) async -> Void)? = nil) async -> ([Product], [SourceStatus]) {
        let now = Date()
        let coolingDown = Set(blockedUntil.filter { $0.value > now }.keys)
        let relevant = providers.filter { $0.isRelevant(query) }
        let active = relevant.filter { options.enabledSources.contains($0.name) && !coolingDown.contains($0.name) }
        var statuses: [SourceStatus] = providers
            .filter { !options.enabledSources.contains($0.name) }
            .map { SourceStatus(name: $0.name, state: .disabled, millis: 0) }
        statuses += providers
            .filter { options.enabledSources.contains($0.name) && !$0.isRelevant(query) }
            .map { SourceStatus(name: $0.name, state: .skipped, millis: 0) }
        statuses += relevant
            .filter { options.enabledSources.contains($0.name) && coolingDown.contains($0.name) }
            .map { SourceStatus(name: $0.name, state: .blocked, millis: 0) }

        // Everything found so far, shown while the rest is still searching.
        let collector = PartialCollector(running: active.map(\.name), fixed: statuses, emit: partial)
        await withTaskGroup(of: (String, Result<[Product], Error>, Int).self) { group in
            for p in active {
                let timeout = options.perSourceTimeout
                group.addTask {
                    let start = ContinuousClock.now
                    let r: Result<[Product], Error> = await Self.withTimeout(timeout) {
                        try await p.search(query) { soFar in await collector.progress(p.name, soFar) }
                    }
                    let elapsed = ContinuousClock.now - start
                    let ms = Int(elapsed.components.seconds * 1000) + Int(elapsed.components.attoseconds / 1_000_000_000_000_000)
                    return (p.name, r, ms)
                }
            }
            for await (name, result, ms) in group {
                switch result {
                case .success(let items):
                    blockedUntil[name] = nil
                    await collector.finish(name, items: items,
                                           status: SourceStatus(name: name, state: items.isEmpty ? .empty : .ok(count: items.count), millis: ms))
                case .failure(let e):
                    let state: SourceState
                    if case FetchError.blocked = e {
                        state = .blocked
                        blockedUntil[name] = Date().addingTimeInterval(blockCooldown)
                    }
                    else { state = .failed((e as? LocalizedError)?.errorDescription ?? e.localizedDescription) }
                    await collector.finish(name, items: nil, status: SourceStatus(name: name, state: state, millis: ms))
                }
            }
        }
        return await collector.result()
    }

    static func sortedStatuses(_ list: [SourceStatus]) -> [SourceStatus] {
        let order = allSourceNames
        return list.sorted { (order.firstIndex(of: $0.name) ?? 99) < (order.firstIndex(of: $1.name) ?? 99) }
    }

    static func withTimeout<T: Sendable>(_ d: Duration, _ op: @escaping @Sendable () async throws -> T) async -> Result<T, Error> {
        await withTaskGroup(of: Result<T, Error>?.self) { g in
            g.addTask {
                do { return .success(try await op()) } catch { return .failure(error) }
            }
            g.addTask {
                try? await Task.sleep(for: d)
                return Task.isCancelled ? nil : .failure(FetchError.timeout)
            }
            var out: Result<T, Error> = .failure(FetchError.timeout)
            for await r in g {
                if let r { out = r; break }
            }
            g.cancelAll()
            return out
        }
    }
}

/// Collects each source's products (final, or streamed so far) and shows the running total at most twice a second
/// while other sources are still searching, plus once whenever a source finishes.
private actor PartialCollector {
    private var items: [String: [Product]] = [:]
    private var done: [String: SourceStatus] = [:]
    private let running: [String]
    private let fixed: [SourceStatus]
    private let emit: (@Sendable ([Product], [SourceStatus]) async -> Void)?
    private var lastEmit: ContinuousClock.Instant?

    init(running: [String], fixed: [SourceStatus], emit: (@Sendable ([Product], [SourceStatus]) async -> Void)?) {
        self.running = running
        self.fixed = fixed
        self.emit = emit
    }

    func progress(_ name: String, _ soFar: [Product]) async {
        guard done[name] == nil else { return }
        items[name] = soFar
        await show(force: false)
    }

    /// `items: nil` (failure) keeps what the source streamed before failing: those products are real.
    func finish(_ name: String, items final: [Product]?, status: SourceStatus) async {
        if let final { items[name] = final }
        done[name] = status
        await show(force: true)
    }

    func result() -> ([Product], [SourceStatus]) {
        (running.flatMap { items[$0] ?? [] }, SearchEngine.sortedStatuses(fixed + running.compactMap { done[$0] }))
    }

    private func show(force: Bool) async {
        let waiting = running.filter { done[$0] == nil }
        guard let emit, !waiting.isEmpty else { return }       // the complete result is returned, not shown here
        let all = running.flatMap { items[$0] ?? [] }
        guard !all.isEmpty else { return }
        let now = ContinuousClock.now
        if !force, let last = lastEmit, now - last < .milliseconds(500) { return }
        lastEmit = now
        let statuses = fixed + running.map { done[$0] ?? SourceStatus(name: $0, state: .loading, millis: 0) }
        await emit(all, SearchEngine.sortedStatuses(statuses))
    }
}
