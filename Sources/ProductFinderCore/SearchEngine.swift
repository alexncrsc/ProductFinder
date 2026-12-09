import Foundation

/// Runs all stores in parallel, survives individual failures, ranks the merged results.
public actor SearchEngine {
    public struct Options: Sendable {
        public var enabledSources: Set<String>
        public var useAppleModel: Bool
        public var maxResults: Int
        public var perSourceTimeout: Duration

        public init(enabledSources: Set<String> = Set(SearchEngine.allSourceNames), useAppleModel: Bool = true,
                    maxResults: Int = 10, perSourceTimeout: Duration = .seconds(14)) {
            self.enabledSources = enabledSources
            self.useAppleModel = useAppleModel
            self.maxResults = maxResults
            self.perSourceTimeout = perSourceTimeout
        }
    }

    public static let allSourceNames = ["Web", "eMAG", "CEL.ro", "Auchan", "Amazon"]

    private let providers: [any ProductProvider]
    private var cache: [String: (date: Date, result: SearchResult)] = [:]
    /// A store that just blocked us is skipped for a while instead of being hammered (and making the user wait).
    private var blockedUntil: [String: Date] = [:]
    private let blockCooldown: TimeInterval = 120
    private let cacheTTL: TimeInterval = 600

    public init(providers: [any ProductProvider] = [WebShopsProvider(), EmagProvider(), CelProvider(), AuchanProvider(), AmazonProvider()]) {
        self.providers = providers
    }

    /// `onPartial` receives ranked results as soon as the fast stores answered, while slower sources (the web
    /// round) are still running; the returned value is always the complete result.
    public func search(_ raw: String, options: Options = .init(),
                       onPartial: (@Sendable (SearchResult) async -> Void)? = nil) async -> SearchResult {
        let key = raw.lowercased().trimmingCharacters(in: .whitespaces) + "|\(options.enabledSources.sorted())|\(options.useAppleModel)|\(options.maxResults)"
        if let hit = cache[key], Date().timeIntervalSince(hit.date) < cacheTTL { return hit.result }

        var query = QueryParser.parse(raw)
        if options.useAppleModel, AppleQueryInterpreter.shouldInterpret(query) {
            query = await AppleQueryInterpreter.interpret(query)
        }

        let (products, statuses) = await fetchAll(query, options: options) { partial, partialStatuses in
            guard let onPartial, !partial.isEmpty else { return }
            let o = Ranker(maxResults: options.maxResults).rank(partial, for: query)
            guard !o.ranked.isEmpty else { return }
            await onPartial(SearchResult(query: query, products: o.ranked, sources: partialStatuses,
                                         sponsoredRemoved: o.sponsoredRemoved, usedAppleModel: query.interpretedByAppleModel,
                                         isPartial: true))
        }
        let outcome = Ranker(maxResults: options.maxResults).rank(products, for: query)
        let result = SearchResult(query: query, products: outcome.ranked, sources: statuses,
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
                          partial: (([Product], [SourceStatus]) async -> Void)? = nil) async -> ([Product], [SourceStatus]) {
        let now = Date()
        let coolingDown = Set(blockedUntil.filter { $0.value > now }.keys)
        let active = providers.filter { options.enabledSources.contains($0.name) && !coolingDown.contains($0.name) }
        var all: [Product] = []
        var statuses: [SourceStatus] = providers
            .filter { !options.enabledSources.contains($0.name) }
            .map { SourceStatus(name: $0.name, state: .disabled, millis: 0) }
        statuses += providers
            .filter { options.enabledSources.contains($0.name) && coolingDown.contains($0.name) }
            .map { SourceStatus(name: $0.name, state: .blocked, millis: 0) }

        await withTaskGroup(of: (String, Result<[Product], Error>, Int).self) { group in
            for p in active {
                let timeout = options.perSourceTimeout
                group.addTask {
                    let start = ContinuousClock.now
                    let r: Result<[Product], Error> = await Self.withTimeout(timeout) { try await p.search(query) }
                    let ms = Int((ContinuousClock.now - start).components.seconds * 1000)
                        + Int((ContinuousClock.now - start).components.attoseconds / 1_000_000_000_000_000)
                    return (p.name, r, ms)
                }
            }
            for await (name, result, ms) in group {
                switch result {
                case .success(let items):
                    all += items
                    blockedUntil[name] = nil
                    statuses.append(SourceStatus(name: name, state: items.isEmpty ? .empty : .ok(count: items.count), millis: ms))
                    // Everything but the slow web round is in: show it now.
                    let pending = active.filter { a in !statuses.contains { $0.name == a.name } }
                    if !pending.isEmpty, pending.allSatisfy({ $0.name == WebShopsProvider.sourceName }) {
                        await partial?(all, statuses + pending.map { SourceStatus(name: $0.name, state: .loading, millis: 0) })
                    }
                case .failure(let e):
                    let state: SourceState
                    if case FetchError.blocked = e {
                        state = .blocked
                        blockedUntil[name] = Date().addingTimeInterval(blockCooldown)
                    }
                    else { state = .failed((e as? LocalizedError)?.errorDescription ?? e.localizedDescription) }
                    statuses.append(SourceStatus(name: name, state: state, millis: ms))
                }
            }
        }
        let order = Self.allSourceNames
        statuses.sort { (order.firstIndex(of: $0.name) ?? 99) < (order.firstIndex(of: $1.name) ?? 99) }
        return (all, statuses)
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
