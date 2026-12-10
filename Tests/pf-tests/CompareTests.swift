import Foundation
@testable import ProductFinderCore

private func item(_ title: String, store: String, price: Double?, currency: String = "RON", rating: Double? = 4.5,
                  reviews: Int? = 100, gtin: String? = nil, path: String? = nil) -> Product {
    let host = store.contains(".") ? store.lowercased() : store.lowercased() + ".ro"
    return Product(title: title, url: URL(string: "https://www.\(host)/\(path ?? String(abs(title.hashValue)))")!,
                   imageURL: URL(string: "https://www.\(host)/i.jpg"), price: price, currency: price == nil ? nil : currency,
                   rating: rating, reviewCount: reviews, store: store, gtin: gtin)
}

/// Version 1.2: one product, every shop's price; all results sorted and filtered; find a link cheaper.
enum CompareTests {
    static let ranker = Ranker(maxResults: 20, useEmbeddings: false)

    // MARK: Offers

    static func sameProductBecomesOffers() {
        let items = [
            item("Casti Over the Ear Sony WH-1000XM5B, Wireless, Noise cancelling, Negru", store: "eMAG", price: 1129.99),
            item("Casti Over the Ear Sony WH-1000XM5S, Wireless, Noise cancelling, Argintiu", store: "eMAG", price: 1149.99),
            item("Sony WH-1000XM5 Premium Wireless Noise Cancelling Headphones", store: "Amazon.de", price: 214.2, currency: "EUR"),
            item("Sony WH-1000XM5 Black", store: "trendyol.com", price: 1421.99),
            item("Husa pentru Sony WH-1000XM5, EVA", store: "eMAG", price: 59.99),
        ]
        let r = ranker.rank(items, for: QueryParser.parse("sony wh-1000xm5")).ranked
        guard let top = r.first else { expect(false, "no results"); return }
        // Colours and the three shops are one product; the case is not.
        expect(top.shopCount == 3, "shops: \(top.offers.map(\.store))")
        expect(top.offers.filter { $0.store == "eMAG" }.count == 1, "one offer per shop (its cheapest)")
        expect(top.offers.first?.store == "eMAG" && top.offers.first?.price == 1129.99, "cheapest first: \(top.offers.map { "\($0.store) \($0.price ?? 0)" })")
        expect(!top.offers.contains { $0.title.contains("Husa") }, "an accessory is never an offer of the product")
        expect(Set(top.offers.map(\.store)) == Set(top.alsoAt + [top.product.store]))
    }

    static func differentProductsStayApart() {
        let items = [
            item("Apple iPhone 15 128GB Black", store: "eMAG", price: 3999),
            item("Apple iPhone 15 256GB Black", store: "CEL.ro", price: 4599),
            item("Samsung Galaxy S24 128GB Onyx Black", store: "eMAG", price: 3499),
            item("Samsung Galaxy S24 128GB Onyx Black", store: "Amazon.de", price: 700, currency: "EUR"),
        ]
        let r = ranker.rank(items, for: QueryParser.parse("telefon"))
        let iphones = r.allMatches.filter { $0.product.title.contains("iPhone") }
        expect(iphones.count == 2 && iphones.allSatisfy { $0.shopCount == 1 }, "128 GB and 256 GB are different products")
        // 700 € is 3,745 lei: within the same-product price range of 3,499 lei, so it merges.
        let s24 = r.allMatches.filter { $0.product.title.contains("S24") }
        expect(s24.count == 1 && s24.first?.shopCount == 2, "\(s24.map { $0.offers.map(\.store) })")

        // A price 3× higher is a bundle or another product, even with the same words.
        let bundle = ranker.rank([item("Lavazza Crema e Aroma cafea boabe 1kg", store: "eMAG", price: 105),
                                  item("Lavazza Crema e Aroma cafea boabe 1kg", store: "kfea.ro", price: 380)],
                                 for: QueryParser.parse("cafea boabe lavazza")).allMatches
        expect(bundle.count == 2, "price ratio guard")
        // Live case: the same drill at 345 lei and a 733 lei listing (a kit with more batteries).
        let drills = ranker.rank([item("Bosch EasyImpact 18V-38 Cordless Impact Wrench, 1 x 2.5 Ah", store: "Amazon.de", price: 345.6),
                                  item("Masina de gaurit Bosch EasyImpact 18V-38, 2 acumulatori, valiza", store: "eMAG", price: 733.82)],
                                 for: QueryParser.parse("bosch easyimpact 18v-38")).allMatches
        expect(drills.count == 2, "2.1× apart without a shared barcode: \(drills.map { $0.offers.map(\.store) })")
    }

    static func barcodeDecides() {
        let a = item("Cafea boabe Lavazza Expert Aroma Piu, 1 kg", store: "eMAG", price: 119.99, gtin: "8000070029637")
        let b = item("Lavazza Aroma Piu Expert cafea boabe 1000g", store: "kfea.ro", price: 102.99, gtin: "8000070029637")
        let r = ranker.rank([a, b], for: QueryParser.parse("cafea boabe lavazza")).ranked
        expect(r.count == 1 && r.first?.shopCount == 2 && r.first?.cheaper?.store == "kfea.ro",
               "\(r.map { $0.offers.map(\.store) })")
    }

    static func categoryPageIsNotAProduct() {
        let page = """
        <html><head><title>Telefoane Mobile - eMAG.ro</title><meta property="og:title" content="Telefoane Mobile"></head>
        <body><h1>Telefoane Mobile</h1><div class="card">Samsung Galaxy S24</div></body></html>
        """
        expect(GenericShopParser.pageProduct(page, pageURL: URL(string: "https://www.emag.ro/telefoane-mobile/c")!) == nil)
        expect(QueryParser.parse("telefoane mobile").productType != nil, "plural 'telefoane' is a phone")
    }

    static func linkErrorsInWords() {
        let u = URL(string: "https://www.kfea.ro/nu-exista")!
        expect(LinkLookup.message(for: FetchError.http(404), url: u) == "That page doesn't exist on kfea.ro any more. Check the link.",
               LinkLookup.message(for: FetchError.http(404), url: u))
        expect(!LinkLookup.message(for: FetchError.blocked("captcha"), url: u).contains("captcha"))
        expect(LinkLookup.message(for: LinkLookup.LookupError.notAProductPage, url: u).contains("single product"))
    }

    static func linkQueryKeepsSizeOnce() {
        let q = LinkLookup.query(for: "Tchibo Barista Caffe Crema cafea boabe 1 kg")
        expect(!q.contains("1 1 kg") && q.hasSuffix("1 kg"), q)
    }

    static func pastedLinkOfferIsKept() {
        let mine = item("Lavazza Crema e Aroma cafea boabe 1kg", store: "kfea.ro", price: 84.99, path: "lavazza-crema-e-aroma")
        let sibling = item("Lavazza Crema e Aroma Profesionala cafea boabe 1kg", store: "kfea.ro", price: 82.99, path: "profesionala")
        let other = item("Cafea boabe, Lavazza Crema e Aroma, 1 kg", store: "eMAG", price: 105.96)
        let plain = ranker.rank([mine, sibling, other], for: QueryParser.parse("lavazza crema e aroma cafea boabe 1kg")).ranked
        expect(plain.first?.offers.filter { $0.store == "kfea.ro" }.count == 1, "normally one offer per shop")
        let pinned = Ranker(maxResults: 20, useEmbeddings: false, pinned: [mine.url])
            .rank([mine, sibling, other], for: QueryParser.parse("lavazza crema e aroma cafea boabe 1kg")).ranked
        let offers = pinned.first?.offers ?? []
        // In the link's own shop only the link counts (8a.ro: the "ash" colour is not a cheaper "coffee" bottle).
        expect(offers.contains { $0.url == mine.url } && !offers.contains { $0.url == sibling.url }, "\(offers.map(\.title))")
        expect(pinned.first?.shopCount == 2, "the same shop twice is still two shops? \(pinned.first?.shopCount ?? 0)")

        // The link's shop is out of stock (or its page carries a promo badge): it is still compared.
        var gone = mine
        gone.inStock = false
        gone.isSponsored = true
        let r = Ranker(maxResults: 20, useEmbeddings: false, pinned: [gone.url])
            .rank([gone, other], for: QueryParser.parse("lavazza crema e aroma cafea boabe 1kg")).ranked
        expect(r.first?.offers.contains { $0.url == gone.url && !$0.inStock } == true, "\(r.map { $0.offers.map(\.store) })")
        expect(ranker.rank([gone, other], for: QueryParser.parse("lavazza crema e aroma cafea boabe 1kg")).ranked
            .allSatisfy { $0.offers.allSatisfy { $0.url != gone.url } }, "without the link, out-of-stock items stay hidden")
    }

    // MARK: All results, sorted and filtered

    static func sortAndFilter() {
        let items = [
            item("Cafea boabe, illy Classico, 250 g", store: "eMAG", price: 39.76, rating: 4.6, reviews: 820),
            item("Cafea boabe Tchibo Exclusive, 1 kg", store: "eMAG", price: 78.31, rating: 4.7, reviews: 141),
            item("Lavazza Coffee Beans Crema e Gusto, 2 kg (2 x 1 kg)", store: "Amazon.de", price: 22.35, currency: "EUR", rating: 4.5, reviews: 15000),
            item("Cafea boabe Julius Meinl Premium, 500 g", store: "kfea.ro", price: 45, rating: nil, reviews: nil),
        ]
        let result = ranker.rank(items, for: QueryParser.parse("cafea boabe"))
        let r = SearchResult(query: QueryParser.parse("cafea boabe"), products: Array(result.ranked.prefix(2)), allMatches: result.allMatches,
                             sources: [], sponsoredRemoved: 0, usedAppleModel: false)
        expect(ResultOrdering.apply(r, sort: .best, filter: ResultFilter()).count == 2, "best match shows the ranked few")

        let cheap = ResultOrdering.apply(r, sort: .priceLow, filter: ResultFilter()).map(\.product.title)
        expect(cheap.first?.contains("illy") == true && cheap.count == 4, "\(cheap)")
        let dear = ResultOrdering.apply(r, sort: .priceHigh, filter: ResultFilter()).map(\.product.title)
        expect(dear.first?.contains("Lavazza") == true, "22.35 € ≈ 120 lei is the dearest: \(dear)")
        // Per kg: Lavazza 2 kg ≈ 60 lei/kg beats illy 250 g at 159 lei/kg.
        let perKg = ResultOrdering.apply(r, sort: .unitPrice, filter: ResultFilter()).map(\.product.title)
        expect(perKg.first?.contains("Lavazza") == true && perKg.last?.contains("illy") == true, "\(perKg)")
        let rated = ResultOrdering.apply(r, sort: .rating, filter: ResultFilter()).map(\.product.title)
        expect(rated.last?.contains("Julius") == true, "unrated last: \(rated)")

        var f = ResultFilter()
        f.onlyRomania = true
        expect(ResultOrdering.apply(r, sort: .best, filter: f).allSatisfy { $0.product.store != "Amazon.de" })
        f = ResultFilter(); f.maxLei = 50
        expect(ResultOrdering.apply(r, sort: .best, filter: f).count == 2, "under 50 lei: illy and Julius Meinl")
        f = ResultFilter(); f.stores = ["kfea.ro"]
        expect(ResultOrdering.apply(r, sort: .best, filter: f).map(\.product.store) == ["kfea.ro"])
        f = ResultFilter(); f.onlyRated = true
        expect(ResultOrdering.apply(r, sort: .best, filter: f).count == 3)
        expect(f.isActive && f.activeCount == 1 && !ResultFilter().isActive)
    }

    static func unitPrices() {
        func unit(_ title: String, _ price: Double) -> String? {
            item(title, store: "eMAG", price: price).unitPriceLabel
        }
        expect(unit("Cafea boabe, illy Classico, 250 g", 39.76) == "159 lei/kg", unit("Cafea boabe, illy Classico, 250 g", 39.76) ?? "nil")
        expect(unit("Bere Ursus 6 x 330 ml", 19.8) == "10 lei/l", unit("Bere Ursus 6 x 330 ml", 19.8) ?? "nil")
        expect(unit("Ulei de masline extravirgin 1L", 59) == "59 lei/l", unit("Ulei de masline extravirgin 1L", 59) ?? "nil")
        expect(unit("Casti Sony WH-1000XM5", 1129) == nil, "no size, no unit price")
        expect(unit("Laptop 15.6 inch 16GB 512GB", 3000) == nil, "storage is not a package size")
        // One size written two ways.
        expect(TextMatch.unifiedSize("1000g") == "1kg" && TextMatch.unifiedSize("1500ml") == "1.5l"
               && TextMatch.unifiedSize("1024gb") == "1tb" && TextMatch.unifiedSize("512gb") == "512gb" && TextMatch.unifiedSize("250g") == "250g")
    }

    // MARK: Find it cheaper

    static func recognisesLinks() {
        expect(LinkLookup.productURL(in: "https://www.emag.ro/casti-sony/pd/D123/")?.host == "www.emag.ro")
        expect(LinkLookup.productURL(in: "  emag.ro/casti-sony/pd/D123/ ")?.absoluteString == "https://emag.ro/casti-sony/pd/D123/")
        expect(LinkLookup.productURL(in: "casti sony wh-1000xm5") == nil, "search words are not a link")
        expect(LinkLookup.productURL(in: "https://www.emag.ro/") == nil, "a home page is not a product")
        expect(LinkLookup.productURL(in: "sony.wh1000") == nil)
        expect(LinkLookup.storeName(URL(string: "https://www.emag.ro/x/pd/1")!) == "eMAG")
        expect(LinkLookup.storeName(URL(string: "https://www.carrefour.ro/x")!) == "Carrefour")
        expect(LinkLookup.storeName(URL(string: "https://www.kfea.ro/x")!) == "kfea.ro")
        expect(LinkLookup.sameLink(URL(string: "https://www.emag.ro/a/pd/D1/?ref=search")!, URL(string: "https://emag.ro/a/pd/D1")!))
    }

    static func searchWordsFromTitle() {
        let cases = [
            ("Casti Over the Ear Sony WH-1000XM5B, Wireless, Bluetooth, Noise cancelling, Negru", "Sony WH-1000XM5"),
            ("Sony WH-1000XM5 Premium Wireless Noise Cancelling Headphones", "Sony WH-1000XM5"),
            ("Telefon mobil Samsung Galaxy S24, Dual SIM, 8GB RAM, 128GB, 5G, Onyx Black", "Telefon mobil Samsung Galaxy S24"),
            ("Cafea boabe, Lavazza Crema e Aroma, 1 kg", "Cafea boabe Lavazza Crema e Aroma 1 kg"),
            ("Apa de Parfum, Aroma Essence,Rose Noir , 35 ml", "Apa de Parfum Aroma Essence 35 ml"),
        ]
        for (title, want) in cases {
            let got = LinkLookup.query(for: title)
            expect(got == want, "\(title) → \(got)")
        }
    }

    static func readsProductPages() throws {
        // eMAG: JSON-LD with raw line breaks in the description; the barcode sits in "mpn".
        let emag = GenericShopParser.pageProduct(try fixture("product-emag"),
                                                 pageURL: URL(string: "https://www.emag.ro/apa-de-parfum-aroma-essence-rose-noir-35-ml-p5/pd/DYYGJ2MBM/")!)
        expect(emag?.title.hasPrefix("Apa de Parfum") == true && emag?.price == 126.52 && emag?.currency == "RON", "\(String(describing: emag))")
        expect(emag?.imageURL != nil)

        // kfea.ro (Magento): only meta tags.
        let kfea = GenericShopParser.pageProduct(try fixture("product-kfea"), pageURL: URL(string: "https://www.kfea.ro/lavazza-crema-e-aroma-cafea-boabe-1kg")!)
        expect(kfea?.title == "Lavazza Crema e Aroma cafea boabe 1kg" && kfea?.price == 84.99 && kfea?.currency == "RON", "\(String(describing: kfea))")

        // Amazon: no structured data, the heading and the buy-box price.
        let amazon = """
        <html><head><title>Amazon.de</title></head><body>
        <span id="productTitle"> Sony WH-1000XM5 Premium Wireless Noise Cancelling Headphones </span>
        <div id="corePrice_feature_div"><span class="a-price"><span class="a-offscreen">214,20 €</span></span></div>
        <img id="landingImage" src="https://m.media-amazon.com/images/I/sony.jpg">
        </body></html>
        """
        let a = GenericShopParser.pageProduct(amazon, pageURL: URL(string: "https://www.amazon.de/dp/B09Y2LL45F")!)
        expect(a?.title.hasPrefix("Sony WH-1000XM5") == true && a?.price == 214.2 && a?.currency == "EUR", "\(String(describing: a))")

        // A page that also lists related products: the page's own product wins.
        let related = """
        <html><head><script type="application/ld+json">
        [{"@type":"Product","name":"Related mug","url":"https://shop.ro/mug","offers":{"@type":"Offer","price":"20","priceCurrency":"RON"}},
         {"@type":"Product","name":"Termos Stanley Classic 1L","offers":{"@type":"Offer","price":"249.99","priceCurrency":"RON"}}]
        </script></head><body></body></html>
        """
        let r = GenericShopParser.pageProduct(related, pageURL: URL(string: "https://shop.ro/termos-stanley")!)
        expect(r?.title == "Termos Stanley Classic 1L" && r?.price == 249.99, "\(String(describing: r))")

        expect(GenericShopParser.pageProduct("<html><body></body></html>", pageURL: URL(string: "https://shop.ro/x")!) == nil)
    }

    static func linkedProductComesFirst() {
        let mine = item("Lavazza Crema e Aroma cafea boabe 1kg", store: "kfea.ro", price: 84.99)
        let other = item("Cafea boabe illy Classico 250 g", store: "eMAG", price: 39.76)
        let rk = ranker.rank([other, mine], for: QueryParser.parse("cafea boabe"))
        let result = SearchResult(query: QueryParser.parse("cafea boabe"), products: rk.ranked, allMatches: rk.allMatches,
                                  sources: [], sponsoredRemoved: 0, usedAppleModel: false)
        let focused = LinkLookup.focus(result, on: mine.url)
        expect(focused.products.first?.product.url == mine.url && focused.allMatches.first?.product.url == mine.url)
    }
}
