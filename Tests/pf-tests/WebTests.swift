import Foundation
@testable import ProductFinderCore

func fixtureData(_ file: String) throws -> Data {
    let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
    return try Data(contentsOf: dir.appendingPathComponent(file))
}

enum WebTests {
    // MARK: Any-shop reader on real pages

    static func jsonLDShop() throws {
        let url = URL(string: "https://www.magazincafea.ro/cafea-boabe")!
        let items = GenericShopParser.parse(try fixture("shop-jsonld"), pageURL: url)
        expect(items.count >= 20)
        expect(items.allSatisfy { $0.store == "magazincafea.ro" && $0.url.host == "www.magazincafea.ro" && $0.url.scheme == "https" })
        expect(items.allSatisfy { !$0.title.isEmpty && $0.imageURL != nil })
        expect(items.filter { $0.price != nil }.count >= items.count - 2)
        expect(items.contains { $0.rating != nil })                          // ratings come from JSON-LD
        expect(items.allSatisfy { $0.currency == nil || $0.currency == "RON" })
        expect(Set(items.map(\.url)).count == items.count)                  // no duplicates
    }

    static func gridShop() throws {
        let items = GenericShopParser.parse(try fixture("shop-grid"), pageURL: URL(string: "https://www.baristas.ro/")!)
        expect(items.count >= 5)
        expect(items.allSatisfy { $0.price != nil && $0.price! > 1 && $0.price! < 100_000 })
        expect(items.allSatisfy { $0.title.split(separator: " ").count >= 2 })
        expect(!items.contains { TextMatch.fold($0.title).contains("adauga in cos") })
        let woo = GenericShopParser.parse(try fixture("shop-woo"), pageURL: URL(string: "https://kaffetop.ro/")!)
        expect(woo.count >= 4)
        expect(woo.allSatisfy { $0.store == "kaffetop.ro" && $0.imageURL != nil })
    }

    // MARK: Synthetic edge cases

    static func jsonLDEdgeCases() {
        let html = """
        <html><head><script type="application/ld+json">
        {"@context":"https://schema.org","@graph":[
          {"@type":"WebSite","name":"Shop"},
          {"@type":"ItemList","itemListElement":[
            {"@type":"ListItem","position":1,"item":{"@type":"Product","name":"Rasnita Hario Skerton","url":"/p/hario",
              "image":["https://shop.example.ro/i/hario.jpg"],"brand":{"@type":"Brand","name":"Hario"},
              "offers":{"@type":"AggregateOffer","lowPrice":"194.07","priceCurrency":"RON"},
              "aggregateRating":{"ratingValue":"9","bestRating":"10","reviewCount":"12"}}},
            {"@type":"ListItem","position":2,"item":{"@type":"Product","name":"Timemore C3 &amp; ESP","url":"https://shop.example.ro/p/c3",
              "offers":{"price":722.89,"priceCurrency":"RON","availability":"https://schema.org/OutOfStock"}}}
          ]}]}
        </script></head><body></body></html>
        """
        let items = GenericShopParser.parse(html, pageURL: URL(string: "https://shop.example.ro/cauta?q=rasnita")!)
        expect(items.count == 2)
        let hario = items.first { $0.title.contains("Hario") }
        expect(hario?.url.absoluteString == "https://shop.example.ro/p/hario")
        expect(hario?.price == 194.07)
        expect(abs((hario?.rating ?? 0) - 4.5) < 0.01)                         // 9/10 → 4.5/5
        expect(hario?.reviewCount == 12)
        expect(hario?.title == "Rasnita Hario Skerton")                       // brand already in the title
        let c3 = items.first { $0.title.contains("Timemore") }
        expect(c3?.title == "Timemore C3 & ESP")                              // entities decoded
        expect(c3?.inStock == false)
    }

    static func gridEdgeCases() {
        let card = { (name: String, old: String, now: String, extra: String) in """
            <li class="product \(extra)"><a href="/produs/\(name.lowercased().replacingOccurrences(of: " ", with: "-"))">
              <img src="/img/\(name.count).jpg" alt="\(name)"></a>
              <h3><a href="/produs/\(name.lowercased().replacingOccurrences(of: " ", with: "-"))">\(name)</a></h3>
              <span class="price"><del><span class="amount">\(old) lei</span></del> <ins><span class="amount">\(now) lei</span></ins></span>
              <a href="?add-to-cart=12" class="button">Adauga in cos</a></li>
            """ }
        let html = "<html><body><ul class=products>"
            + card("Cana termica Contigo", "129,99", "99,90", "")
            + card("Cana termica Stanley Classic", "1.249,00", "1.099,00", "")
            + card("Cana termica Emsa Travel", "150", "119", "sponsored")
            + "</ul></body></html>"
        let items = GenericShopParser.parse(html, pageURL: URL(string: "https://mic-magazin.ro/cani")!)
        expect(items.count == 3)
        let contigo = items.first { $0.title == "Cana termica Contigo" }
        expect(contigo?.price == 99.90)                                       // sale price, not the crossed-out one
        expect(contigo?.url.absoluteString == "https://mic-magazin.ro/produs/cana-termica-contigo")
        expect(items.first { $0.title.contains("Stanley") }?.price == 1099)
        expect(items.first { $0.title.contains("Emsa") }?.isSponsored == true)
        expect(items.allSatisfy { $0.currency == "RON" && $0.imageURL?.host == "mic-magazin.ro" })

        // A single price on a page (a banner) is not a product listing.
        let banner = "<html><body><div><a href='/promo'><img src='/b.jpg'></a><span>Doar 99 lei</span></div></body></html>"
        expect(GenericShopParser.parse(banner, pageURL: URL(string: "https://x.ro/")!).isEmpty)
        // Links to other sites are never shown as this shop's products.
        let foreign = "<html><body>" + String(repeating: "<div><a href='https://other.com/p/1'><img src='a.jpg'></a><a href='https://other.com/p/1'>Produs extern bun</a><span>10 lei</span></div>", count: 3) + "</body></html>"
        expect(GenericShopParser.parse(foreign, pageURL: URL(string: "https://x.ro/")!).isEmpty)
    }

    static func priceParsing() {
        func p(_ s: String) -> Double? { GenericShopParser.parsePrice(s, defaultCurrency: "RON")?.value }
        expect(p("1.299,99 lei") == 1299.99)
        expect(p("59 RON") == 59)
        expect(p("€ 49.90") == 49.90)
        expect(GenericShopParser.parsePrice("€ 49.90", defaultCurrency: nil)?.currency == "EUR")
        expect(p("$1,299.00") == 1299)
        expect(p("1 099 lei") == 1099)
        expect(p("12 buc") == nil)
        expect(p("Livrare in 2 zile") == nil)
        expect(p("leite 5") == nil)
    }

    // MARK: Auchan API

    static func auchan() throws {
        let json = try JSONSerialization.jsonObject(with: try fixtureData("auchan.json"))
        let items = AuchanProvider.parse(json)
        expect(items.count == 3)
        expect(items.allSatisfy { $0.store == "Auchan" && $0.url.host == "www.auchan.ro" && $0.imageURL != nil && $0.price != nil })
        expect(AuchanProvider.parse(["not": "a list"]).isEmpty)
    }

    // MARK: Web search parsing (organic only)

    static func duckDuckGo() throws {
        let urls = try WebShopsProvider.parseDuckDuckGo(try fixture("ddg"))
        expect(urls.count >= 5)
        expect(!urls.contains { ($0.host ?? "").contains("duckduckgo") })
        let ad = """
        <div class="result results_links result--ad"><a class="result__a" href="https://ads.example.com/x">Ad</a></div>
        <div class="result results_links"><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fshop.ro%2Fp&rut=1">Shop</a></div>
        """
        let parsed = try WebShopsProvider.parseDuckDuckGo(ad)
        expect(parsed.map(\.absoluteString) == ["https://shop.ro/p"])          // ad dropped, redirect decoded
    }

    static func bing() throws {
        let urls = try WebShopsProvider.parseBing(try fixture("bing"))
        expect(urls.count >= 5)
        expect(urls.allSatisfy { !($0.host ?? "").hasSuffix("bing.com") })
        expect(urls.contains { $0.host == "www.kfea.ro" })
        let real = WebShopsProvider.decodeBing("https://www.bing.com/ck/a?!&&p=x&u=a1aHR0cHM6Ly93d3cua2ZlYS5yby9jYWZlYQ&ntb=1")
        expect(real?.absoluteString == "https://www.kfea.ro/cafea")
        let ads = "<ol><li class=\"b_ad\"><h2><a href=\"https://ad.com\">ad</a></h2></li><li class=\"b_algo\"><h2><a href=\"https://shop.ro/x\">x</a></h2></li></ol>"
        let organic = try WebShopsProvider.parseBing(ads).map(\.absoluteString)
        expect(organic == ["https://shop.ro/x"])
    }

    static func pickShops() {
        let urls = ["https://www.emag.ro/x", "https://en.wikipedia.org/wiki/Coffee", "https://kfea.ro/",
                    "https://www.kfea.ro/cafea/cafea-boabe", "https://blog.shop.ro/blog/top-10", "https://www.youtube.com/watch?v=1",
                    "http://mic-magazin.ro/cani", "https://shop.ro/review/x", "https://cafea.ro/doc.pdf"].compactMap(URL.init(string:))
        let picked = WebShopsProvider.pickShops(urls).map(\.absoluteString)
        expect(picked == ["https://www.kfea.ro/cafea/cafea-boabe", "https://mic-magazin.ro/cani"])
    }

    static func shopSearchURL() {
        let form = "<form action='/cautare' method='get'><input type='text' name='q'><input type='hidden' name='lang' value='ro'></form>"
        let u1 = WebShopsProvider.shopSearchURL(html: form, pageURL: URL(string: "https://www.shop.ro/")!, query: "cana termica")
        expect(u1?.absoluteString == "https://www.shop.ro/cautare?q=cana%20termica&lang=ro")
        let post = "<form action='/login' method='post'><input name='q'></form><link href='/wp-content/plugins/woocommerce/x.css'>"
        let u2 = WebShopsProvider.shopSearchURL(html: post, pageURL: URL(string: "https://cafea.ro/magazin/")!, query: "boabe")
        expect(u2?.absoluteString == "https://cafea.ro/?s=boabe&post_type=product")
        let shopify = "<script src='https://cdn.shopify.com/s/x.js'></script>"
        let u3 = WebShopsProvider.shopSearchURL(html: shopify, pageURL: URL(string: "https://roast.com/collections/all")!, query: "beans")
        expect(u3?.absoluteString == "https://roast.com/search?q=beans&type=product")
        let foreignForm = "<form action='https://google.com/search'><input name='q'></form>"
        expect(WebShopsProvider.shopSearchURL(html: foreignForm, pageURL: URL(string: "https://x.ro/")!, query: "a") == nil)
    }

    static func regionOfWebShops() {
        func prod(_ store: String) -> Product { Product(title: "a b", url: URL(string: "https://x.ro/a")!, imageURL: nil, price: nil, currency: nil, rating: nil, reviewCount: nil, store: store) }
        expect(prod("kfea.ro").region == "RO")
        expect(prod("roastery.de").region == "INTL")
        expect(prod("Amazon.de").region == "INTL")
        expect(prod("eMAG").region == "RO")
    }
}

// MARK: Progressive results

private struct SlowStore: ProductProvider {
    let name: String
    let region = "RO"
    let delay: Duration
    let items: [Product]
    func search(_ query: SearchQuery) async throws -> [Product] {
        try await Task.sleep(for: delay)
        return items
    }
}

final class PartialBox: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [SearchResult] = []
    func add(_ r: SearchResult) { lock.lock(); values.append(r); lock.unlock() }
    var all: [SearchResult] { lock.lock(); defer { lock.unlock() }; return values }
}

enum PartialTests {
    static func fastStoresShowFirst() async {
        func good(_ t: String, _ s: String) -> Product {
            Product(title: t, url: URL(string: "https://\(s.lowercased()).ro/\(abs(t.hashValue))")!, imageURL: nil, price: 100,
                    currency: "RON", rating: 4.5, reviewCount: 100, store: s)
        }
        let engine = SearchEngine(providers: [
            SlowStore(name: "Web", delay: .milliseconds(600), items: [good("Casti wireless Sony", "shop.ro")]),
            SlowStore(name: "eMAG", delay: .milliseconds(20), items: [good("Casti wireless JBL", "eMAG")]),
        ])
        let box = PartialBox()
        let final = await engine.search("casti wireless", options: .init(enabledSources: ["Web", "eMAG"], useAppleModel: false)) { box.add($0) }
        let partials = box.all
        expect(partials.count == 1)
        expect(partials.first?.isPartial == true)
        expect(partials.first?.products.count == 1)
        expect(partials.first?.sources.first { $0.name == "Web" }?.state == .loading)
        expect(final.isPartial == false)
        expect(final.products.count == 2)
    }
}

enum MatchRegressionTests {
    static func loosePhrase() {
        expect(TextMatch.Doc("Hrana uscata pentru pisici sterilizate").has("hrana pisici"))
        expect(TextMatch.Doc("Masina de gaurit fara fir Bosch").has("masina de gaurit"))
        expect(!TextMatch.Doc("Pisici de plus si hrana pentru caini").has("hrana pisici"))      // wrong order
        expect(!TextMatch.Doc("Hrana premium completa super premium nutritiva pisici").has("hrana pisici")) // too far apart
    }

    static func wrongProductTypeExcluded() {
        let q = QueryParser.parse("bormasina fara fir")
        func p(_ t: String) -> Product {
            Product(title: t, url: URL(string: "https://x.ro/\(abs(t.hashValue))")!, imageURL: nil, price: 300, currency: "RON",
                    rating: 4.7, reviewCount: 500, store: "eMAG")
        }
        let r = Ranker().rank([p("Surubelnita fara fir cu impact Einhell"), p("Cheie cu impact fara fir ONEVAN"),
                               p("Bormasina fara fir Bosch GSR 12V")], for: q).ranked
        expect(r.map(\.product.title) == ["Bormasina fara fir Bosch GSR 12V"])
    }

    static func dripBagsNotFilters() {
        func p(_ t: String) -> Product {
            Product(title: t, url: URL(string: "https://x.ro/\(abs(t.hashValue))")!, imageURL: nil, price: 60, currency: "RON",
                    rating: 4.7, reviewCount: 500, store: "Amazon.com")
        }
        let items = [p("100Pcs Portable Coffee Filter Paper Bags,Hanging Ear Drip Coffee Bag"),
                     p("500 Pcs Drip Coffee Filter Bags Single Serve Coffee Filters Disposable"),
                     p("Mix Drop Drip Coffe Bags - Single Origins / 12 drip bags"),
                     p("Drip Coffee Bags Colombia Specialty, 10 x 10g")]
        let q = QueryParser.parse("coffee drip bags")
        expect(q.productType?.forms.contains("drip bags") == true)
        let r = Ranker().rank(items, for: q).ranked.map(\.product.title)
        expect(Set(r) == ["Mix Drop Drip Coffe Bags - Single Origins / 12 drip bags", "Drip Coffee Bags Colombia Specialty, 10 x 10g"])
        // Asking for the filters themselves still finds them.
        let f = Ranker().rank(items, for: QueryParser.parse("drip coffee filter bags")).ranked.map(\.product.title)
        expect(f.contains("500 Pcs Drip Coffee Filter Bags Single Serve Coffee Filters Disposable"))
        // Romanian works too.
        expect(QueryParser.parse("cafea drip").productType?.forms.contains("drip bags") == true)
    }

    static func everyWordMustMatch() {
        func p(_ t: String) -> Product {
            Product(title: t, url: URL(string: "https://x.ro/\(abs(t.hashValue))")!, imageURL: nil, price: 200, currency: "RON",
                    rating: 4.7, reviewCount: 500, store: "eMAG")
        }
        let items = [p("Carhartt WIPSCRIPTER UNISEX - Caciula - black"), p("Ghiozdan gradinita copii, Cars"),
                     p("Ghiozdan Carhartt Mini Classic, poliester, negru"), p("Carhartt 21L Classic Backpack")]
        let q = QueryParser.parse("carhart ghiozdan")
        expect(q.storeQueryRO.contains("carhartt") && q.storeQueryEN.contains("backpack"))
        let r = Set(Ranker().rank(items, for: q).ranked.map(\.product.title))
        expect(r == ["Ghiozdan Carhartt Mini Classic, poliester, negru", "Carhartt 21L Classic Backpack"])
        // Colours and audiences are soft: a title without "negru" still counts.
        let soft = Ranker().rank([p("Rucsac Carhartt 27L"), p("Rucsac Nike")], for: QueryParser.parse("rucsac carhartt negru")).ranked
        expect(soft.map(\.product.title) == ["Rucsac Carhartt 27L"])
        expect(Ranker.allowedMissing(requiredCount: 2) == 0 && Ranker.allowedMissing(requiredCount: 3) == 1)
    }

    static func brandTypos() {
        expect(Brands.correction(for: "carhart") == "carhartt")
        expect(Brands.correction(for: "samsumg") == "samsung")
        expect(Brands.correction(for: "samsnug") == "samsung")
        expect(Brands.correction(for: "logitec") == "logitech")
        expect(Brands.correction(for: "delongi") == "delonghi")
        // Real words near a brand are left alone.
        for w in ["colombia", "garden", "salmon", "gigabytes", "mobile", "liquid", "sonor", "dream", "razor", "laptop", "negru", "iarna"] {
            expect(Brands.correction(for: w) == nil, "\(w) must not be corrected")
        }
        expect(QueryParser.parse("cafea colombia").storeQueryRO == "cafea colombia")
    }

    static func lexiconIsConsistent() {
        // A form in two entries would make the parser pick one at random.
        var seen: [String: Int] = [:]
        for (i, e) in Lexicon.entries.enumerated() {
            for f in Set(e.allForms) {
                if let j = seen[f], j != i { expect(false, "'\(f)' is in two lexicon entries") }
                seen[f] = i
            }
            expect(!e.en.isEmpty && !e.ro.isEmpty)
        }
        // Romanian and English find the same concept.
        for (ro, en) in [("ghiozdan", "backpack"), ("caciula", "beanie"), ("drujba", "chainsaw"), ("tensiometru", "blood pressure monitor"),
                         ("acvariu", "aquarium"), ("lanterna", "flashlight"), ("furtun", "garden hose"), ("papusa", "doll")] {
            expect(QueryParser.parse(ro).productType?.en == QueryParser.parse(en).productType?.en, "\(ro) / \(en)")
            expect(QueryParser.parse(ro).storeQueryEN == QueryParser.parse(en).storeQueryEN)
        }
    }
}
