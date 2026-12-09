import Foundation
@testable import ProductFinderCore

private struct FakeStore: ProductProvider {
    let name: String
    let region = "RO"
    var delay: Duration = .zero
    var error: Error?
    var items: [Product] = []
    func search(_ query: SearchQuery) async throws -> [Product] {
        if delay > .zero { try await Task.sleep(for: delay) }
        if let error { throw error }
        return items
    }
}

private func good(_ title: String, _ store: String) -> Product {
    Product(title: title, url: URL(string: "https://example.com/\(store)/\(abs(title.hashValue))")!,
            imageURL: URL(string: "https://example.com/i.jpg"), price: 100, currency: "RON",
            rating: 4.6, reviewCount: 300, store: store)
}

enum EngineTests {
    static func failingAndSlowStores() async throws {
        let engine = SearchEngine(providers: [
            FakeStore(name: "eMAG", items: [good("Casti wireless Anker", "eMAG"), good("Casti wireless JBL", "eMAG")]),
            FakeStore(name: "CEL.ro", error: FetchError.network("offline")),
            FakeStore(name: "Amazon", delay: .seconds(30)),
        ])
        let start = ContinuousClock.now
        let r = await engine.search("casti wireless", options: .init(useAppleModel: false, perSourceTimeout: .seconds(1)))
        let elapsed = ContinuousClock.now - start
        expect(r.products.count == 2)
        expect(elapsed < .seconds(3))                       // the hanging store did not block the search
        expect(r.sources.first { $0.name == "eMAG" }?.state == .ok(count: 2))
        if case .failed = r.sources.first(where: { $0.name == "CEL.ro" })?.state {} else { expect(false) }
        if case .failed = r.sources.first(where: { $0.name == "Amazon" })?.state {} else { expect(false) }
    }

    static func blockedStoreCoolsDown() async throws {
        let engine = SearchEngine(providers: [
            FakeStore(name: "eMAG", items: [good("Casti wireless Anker", "eMAG")]),
            FakeStore(name: "Amazon", error: FetchError.blocked("captcha")),
        ])
        let r1 = await engine.search("casti wireless", options: .init(useAppleModel: false))
        expect(r1.sources.first { $0.name == "Amazon" }?.state == .blocked)
        // Second search: Amazon is skipped immediately (0 ms) instead of being hit again.
        let r2 = await engine.search("casti bluetooth", options: .init(useAppleModel: false))
        let amazon = r2.sources.first { $0.name == "Amazon" }
        expect(amazon?.state == .blocked && amazon?.millis == 0)
        expect(r2.products.count == 1)
    }
}
