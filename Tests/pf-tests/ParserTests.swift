import Foundation
@testable import ProductFinderCore

func fixture(_ name: String) throws -> String {
    let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
    return try String(contentsOf: dir.appendingPathComponent(name + ".html"), encoding: .utf8)
}

struct StoreParserTests {
    func emagParsesCards() throws {
        let items = try EmagProvider.parse(try fixture("emag"))
        expect(items.count >= 40)
        for p in items {
            expect(!p.title.isEmpty)
            expect(p.url.host == "www.emag.ro")
            expect(p.imageURL != nil)
            expect(p.price != nil && p.price! > 0)
            expect(p.currency == "RON")
        }
        let first = try require(items.first)
        expect(first.title == "Casti bluetooth wireless Pro pentru Android si iPhone")
        expect(first.price == 30.29)
        expect(first.rating == 3.56)
        expect(first.reviewCount == 9)
        expect(items.filter { $0.rating != nil }.count >= 30)
    }

    func celParsesCards() throws {
        let items = try CelProvider.parse(try fixture("cel"))
        expect(items.count >= 20)
        for p in items {
            expect(!p.title.isEmpty)
            expect(p.url.host == "www.cel.ro")
            expect(p.imageURL != nil)
        }
        let first = try require(items.first)
        expect(first.title.hasPrefix("Casti wireless Motorola"))
        expect(first.price == 919)
        // "recomandat" stamp = store promotion, not an ad.
        expect(items.contains { $0.isStorePromoted })
    }

    func amazonParsesAndFlagsSponsored() throws {
        let items = try AmazonProvider.parse(try fixture("amazon"), host: "www.amazon.de")
        expect(items.count >= 10)
        let sony = try require(items.first { $0.url.absoluteString.hasSuffix("/dp/B0BTDX26B2") })
        expect(sony.title.hasPrefix("Sony WH-CH720N"))
        expect(sony.rating == 4.5)
        expect(sony.reviewCount == 17118)
        expect(sony.price == 322.41)
        expect(sony.currency == "RON")
        expect(sony.isSponsored == false)
        expect(sony.imageURL?.absoluteString.contains("_AC_UL640_") == true)
        // In this page Amazon's ads live in separate ad widgets (AdHolder carousels) that are never parsed.
        expect(!items.contains { $0.title.contains("Alpine Muffy") })
        expect(items.allSatisfy { !$0.isSponsored })

        // An ad placed as a normal result is flagged.
        let synthetic = """
        <div data-component-type="s-search-result" data-asin="B000000001" class="s-result-item AdHolder">
          <h2 aria-label="Sponsored Ad – Some Headphones"><span>Some Headphones</span></h2>
          <span class="puis-sponsored-label-text">Sponsored</span>
          <span class="a-price"><span class="a-offscreen">€19.99</span></span></div>
        <div data-component-type="s-search-result" data-asin="B000000002" class="s-result-item">
          <h2 aria-label="Organic Headphones Pro"><span>Organic Headphones Pro</span></h2>
          <span class="a-price"><span class="a-offscreen">€29.99</span></span></div>
        """
        let syn = try AmazonProvider.parse(synthetic, host: "www.amazon.de")
        expect(syn.count == 2)
        expect(syn.first { $0.title == "Some Headphones" }?.isSponsored == true)
        expect(syn.first { $0.title == "Organic Headphones Pro" }?.isSponsored == false)
        expect(syn.first?.currency == "EUR")
    }

    func challengeDetection() {
        expect(ParseUtil.looksLikeChallenge("<html><title>Robot Check</title></html>"))
        expect(!ParseUtil.looksLikeChallenge(String(repeating: "<div>product</div>", count: 1000)))
    }

    func priceParsing() {
        expect(ParseUtil.price("1.473,35 lei") == 1473.35)
        expect(ParseUtil.price("RON 322.41") == 322.41)
        expect(ParseUtil.price("30,29") == 30.29)
        expect(ParseUtil.price("1,199.99") == 1199.99)
        expect(ParseUtil.price("1.199") == 1199)
        expect(ParseUtil.price("€29.99") == 29.99)
        expect(ParseUtil.count("(2,181)") == 2181)
        expect(ParseUtil.count("17,118 ratings") == 17118)
        expect(ParseUtil.count("1.2K") == 1200)
    }
}
