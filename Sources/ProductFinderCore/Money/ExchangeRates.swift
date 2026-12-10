import Foundation
import os

/// Exchange rates to lei from the National Bank of Romania (BNR), refreshed daily and saved for offline use.
public final class ExchangeRates: Sendable {
    public static let shared = ExchangeRates()

    /// Used before the first download and when there was never internet: BNR reference rates, 10 Dec 2026.
    public static let fallback: [String: Double] = ["RON": 1, "EUR": 5.3497, "USD": 4.9206, "GBP": 6.4122]
    static let feed = URL(string: "https://curs.bnr.ro/nbrfxrates.xml")!
    /// BNR publishes once per working day (about 13:00), so twice a day is plenty.
    static let maxAge: TimeInterval = 12 * 3600

    struct State: Codable, Sendable {
        var rates: [String: Double]
        /// The BNR publishing date of these rates ("2026-12-10"); nil for the built-in fallback.
        var date: String?
        var fetchedAt: Date?
    }

    private let state: OSAllocatedUnfairLock<State>
    private let refreshing = OSAllocatedUnfairLock(initialState: false)
    private let storeURL: URL?

    public static var defaultStoreURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ProductFinder/rates.json")
    }

    /// `storeURL: nil` keeps everything in memory (tests).
    public init(storeURL: URL? = ExchangeRates.defaultStoreURL) {
        self.storeURL = storeURL
        var initial = State(rates: Self.fallback, date: nil, fetchedAt: nil)
        if let storeURL, let data = try? Data(contentsOf: storeURL),
           let saved = try? JSONDecoder().decode(State.self, from: data), saved.rates["EUR"] != nil {
            initial = saved
            initial.rates["RON"] = 1
        }
        state = OSAllocatedUnfairLock(initialState: initial)
    }

    /// Lei for one unit of `code` ("EUR" → 5.35). Nil for a currency BNR doesn't list.
    public func rate(_ code: String) -> Double? {
        let c = code.uppercased()
        if c == "RON" || c == "LEI" { return 1 }
        return state.withLock { $0.rates[c] }
    }

    public func toRON(_ amount: Double, _ currency: String?) -> Double? {
        rate(currency ?? "RON").map { amount * $0 }
    }

    /// BNR date of the rates in use, or nil when the built-in ones are used.
    public var publishedDate: String? { state.withLock { $0.date } }

    var isStale: Bool {
        state.withLock { s in s.fetchedAt.map { Date().timeIntervalSince($0) > Self.maxAge } ?? true }
    }

    /// Downloads today's rates when the saved ones are older than 12 hours. Never throws: on any failure the
    /// rates in use stay. Returns true when new rates were stored.
    @discardableResult
    public func refresh(client: HTTPClient = .shared, force: Bool = false) async -> Bool {
        guard force || isStale else { return false }
        let alreadyRunning = refreshing.withLock { r -> Bool in
            if r { return true }
            r = true
            return false
        }
        if alreadyRunning { return false }
        defer { refreshing.withLock { $0 = false } }
        guard let xml = try? await client.html(Self.feed, acceptLanguage: "ro-RO,ro;q=0.9", attempts: 2) else { return false }
        return apply(xml)
    }

    /// Starts `refresh()` without waiting for it (used at the start of each search).
    public func refreshInBackgroundIfStale() {
        guard isStale else { return }
        Task.detached(priority: .utility) { await self.refresh() }
    }

    /// Stores rates parsed from a BNR XML document. False when the document has no usable rates.
    @discardableResult
    func apply(_ xml: String, now: Date = Date()) -> Bool {
        let parsed = Self.parseBNR(xml)
        guard let eur = parsed.rates["EUR"], eur > 1, eur < 20 else { return false }
        var rates = parsed.rates
        rates["RON"] = 1
        let new = State(rates: rates, date: parsed.date, fetchedAt: now)
        state.withLock { $0 = new }
        if let storeURL {
            try? FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(new) { try? data.write(to: storeURL, options: .atomic) }
        }
        return true
    }

    /// `<Rate currency="EUR">5.3497</Rate>`, `<Rate currency="HUF" multiplier="100">1.4558</Rate>` → per-unit lei.
    static func parseBNR(_ xml: String) -> (date: String?, rates: [String: Double]) {
        var rates: [String: Double] = [:]
        let rateRegex = try! NSRegularExpression(
            pattern: #"<Rate\s+currency="([A-Z]{3})"(?:\s+multiplier="(\d+)")?\s*>\s*([\d.]+)\s*</Rate>"#)
        let ns = xml as NSString
        for m in rateRegex.matches(in: xml, range: NSRange(location: 0, length: ns.length)) {
            let code = ns.substring(with: m.range(at: 1))
            let mult = m.range(at: 2).location != NSNotFound ? Double(ns.substring(with: m.range(at: 2))) ?? 1 : 1
            guard let v = Double(ns.substring(with: m.range(at: 3))), v > 0, mult > 0 else { continue }
            rates[code] = v / mult
        }
        var date: String?
        if let r = xml.range(of: #"<Cube date="(\d{4}-\d{2}-\d{2})""#, options: .regularExpression) {
            date = String(xml[r].dropFirst(12).prefix(10))
        }
        return (date, rates)
    }
}
