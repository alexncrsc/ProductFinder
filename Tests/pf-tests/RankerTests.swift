import Foundation
@testable import ProductFinderCore

private func item(_ title: String, store: String = "eMAG", price: Double = 200, rating: Double? = 4.5,
                  reviews: Int? = 100, sponsored: Bool = false, inStock: Bool = true) -> Product {
    Product(title: title, url: URL(string: "https://example.com/\(abs(title.hashValue))-\(store)")!,
            imageURL: URL(string: "https://example.com/i.jpg"), price: price, currency: "RON",
            rating: rating, reviewCount: reviews, store: store, isSponsored: sponsored, inStock: inStock)
}

struct RankerTests {
    let ranker = Ranker(maxResults: 10, useEmbeddings: false)

    func sponsoredAndOutOfStockNeverShown() {
        let q = QueryParser.parse("casti wireless")
        let out = ranker.rank([
            item("Casti wireless Sony A", sponsored: true),
            item("Casti wireless JBL B", inStock: false),
            item("Casti wireless Anker C"),
        ], for: q)
        expect(out.ranked.map(\.product.title) == ["Casti wireless Anker C"])
        expect(out.sponsoredRemoved == 1)
    }

    func budgetIsRespected() {
        let q = QueryParser.parse("casti wireless sub 300 lei")
        let out = ranker.rank([item("Casti wireless X", price: 299), item("Casti wireless Y", price: 301)], for: q)
        expect(out.ranked.map(\.product.title) == ["Casti wireless X"])
    }

    func manyGoodReviewsBeatFewPerfectOnes() {
        let q = QueryParser.parse("casti wireless")
        let out = ranker.rank([
            item("Casti wireless Perfect", rating: 5.0, reviews: 2),
            item("Casti wireless Proven", rating: 4.7, reviews: 3000),
        ], for: q)
        expect(out.ranked.first?.product.title == "Casti wireless Proven")
    }

    func accessoriesAreDemoted() {
        let q = QueryParser.parse("casti wireless")
        let out = ranker.rank([
            item("Husa pentru casti wireless", rating: 4.9, reviews: 5000),
            item("Casti wireless Anker Soundcore", rating: 4.5, reviews: 300),
        ], for: q)
        expect(out.ranked.first?.product.title == "Casti wireless Anker Soundcore")
    }

    func irrelevantItemsDropped() {
        let q = QueryParser.parse("aspirator robot")
        let out = ranker.rank([
            item("Carucior pliabil pentru scari", rating: 4.9, reviews: 9000),
            item("Aspirator robot Roborock Q7", rating: 4.6, reviews: 500),
        ], for: q)
        expect(out.ranked.map(\.product.title) == ["Aspirator robot Roborock Q7"])
    }

    func duplicatesAcrossStoresMerged() {
        let q = QueryParser.parse("sony wh-ch720n")
        let out = ranker.rank([
            item("Casti Sony WH-CH720N wireless noise cancelling negru", store: "eMAG", reviews: 800),
            item("Casti Sony WH-CH720N wireless noise cancelling negru", store: "CEL.ro", rating: nil, reviews: nil),
        ], for: q)
        expect(out.ranked.count == 1)
        expect(out.ranked[0].alsoAt == ["CEL.ro"])
    }

    func namedModelIsMandatory() {
        let q = QueryParser.parse("sony wh-1000xm5")
        let out = ranker.rank([
            item("Casti Sony WH-1000XM5B negru"),
            item("Casti Sony WH-CH520 albastru", rating: 4.9, reviews: 9000),
        ], for: q)
        expect(out.ranked.map(\.product.title) == ["Casti Sony WH-1000XM5B negru"])
    }

    func nonsenseWordsGiveNoResults() {
        let q = AppleQueryInterpreter.merge(QueryParser.parse("xqzv blorptastic gadget"), modelOutput: "gadget")
        var p = item("Traducator inteligent bidirectional", rating: 4.8, reviews: 23)
        p.category = "Telefoane & Tablete/Gadgets"
        expect(ranker.rank([p], for: q).ranked.isEmpty)
    }

    func negativeTermsExcluded() {
        let q = QueryParser.parse("aspirator robot fara sac")
        let out = ranker.rank([item("Aspirator robot cu sac"), item("Aspirator robot Xiaomi")], for: q)
        expect(out.ranked.map(\.product.title) == ["Aspirator robot Xiaomi"])
    }
}
