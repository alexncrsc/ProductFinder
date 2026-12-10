import Foundation
@testable import ProductFinderCore

private func phone(_ title: String, store: String = "eMAG", price: Double = 3000) -> Product {
    Product(title: title, url: URL(string: "https://shop.ro/p/\(abs(title.hashValue))-\(store)")!,
            imageURL: URL(string: "https://shop.ro/i.jpg"), price: price, currency: "RON",
            rating: 4.6, reviewCount: 300, store: store)
}

/// Version 1.1: correct lei, exact models, no category pages, prices read right.
enum AccuracyTests {
    // A trimmed copy of https://curs.bnr.ro/nbrfxrates.xml (10 Dec 2026).
    static let bnrXML = """
    <?xml version="1.0" encoding="utf-8"?>
    <DataSet xmlns="https://www.bnr.ro/xsd"><Header><Publisher>National Bank of Romania</Publisher>
    <PublishingDate>2026-12-10</PublishingDate></Header><Body><OrigCurrency>RON</OrigCurrency>
    <Cube date="2026-12-10"><Rate currency="CHF">5.7323</Rate><Rate currency="EUR">5.3497</Rate>
    <Rate currency="GBP">6.4122</Rate><Rate currency="HUF" multiplier="100">1.4558</Rate>
    <Rate currency="USD">4.9206</Rate></Cube></Body></DataSet>
    """

    static func exchangeRates() {
        let parsed = ExchangeRates.parseBNR(bnrXML)
        expect(parsed.date == "2026-12-10", "date \(parsed.date ?? "nil")")
        expect(parsed.rates["EUR"] == 5.3497)
        expect(parsed.rates["USD"] == 4.9206)
        expect(abs((parsed.rates["HUF"] ?? 0) - 0.014558) < 1e-9, "multiplier 100 divides")

        let rates = ExchangeRates(storeURL: nil)
        expect(rates.rate("EUR") == ExchangeRates.fallback["EUR"], "built-in rates before any download")
        expect(rates.publishedDate == nil)
        expect(rates.rate("CHF") == nil, "fallback has no CHF")
        expect(rates.apply(bnrXML))
        expect(rates.rate("CHF") == 5.7323, "every BNR currency is known after a download")
        expect(rates.rate("lei") == 1 && rates.rate("RON") == 1)
        expect(rates.toRON(100, "EUR") == 534.97)
        expect(rates.publishedDate == "2026-12-10")
        expect(!rates.isStale, "fresh after a download")

        // Garbage (an error page) never replaces good rates.
        expect(!rates.apply("<html>Service unavailable</html>"))
        expect(!rates.apply(#"<Rate currency="EUR">0.5</Rate>"#), "absurd EUR rate refused")
        expect(rates.rate("EUR") == 5.3497)

        // Saved rates are used at the next start.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("pf-rates-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        expect(ExchangeRates(storeURL: file).apply(bnrXML))
        let reloaded = ExchangeRates(storeURL: file)
        expect(reloaded.rate("GBP") == 6.4122 && reloaded.publishedDate == "2026-12-10", "rates survive a restart")

        // Budgets and prices use the shared rates (EUR ≈ 5.35, not the old 5.05).
        expect((Currency.toRON(100, "EUR") ?? 0) > 520)
        let eur = Product(title: "x", url: URL(string: "https://a.de/x")!, imageURL: nil, price: 100, currency: "EUR",
                          rating: nil, reviewCount: nil, store: "Amazon.de")
        expect(eur.approxLeiLabel?.hasPrefix("≈ ") == true && eur.approxLeiLabel?.hasSuffix(" lei") == true, eur.approxLeiLabel ?? "nil")
        let ron = Product(title: "x", url: URL(string: "https://a.ro/x")!, imageURL: nil, price: 100, currency: "RON",
                          rating: nil, reviewCount: nil, store: "a.ro")
        expect(ron.approxLeiLabel == nil, "no ≈ for lei prices")
        expect(Product.lei(2240.4) == "2.240 lei" && Product.lei(46.5) == "46,50 lei", "\(Product.lei(2240.4)) \(Product.lei(46.5))")
        // One Romanian style everywhere, whatever the Mac's language.
        expect(Product.format(1145.95, "RON") == "1.145,95 lei" && Product.format(1500, "RON") == "1.500 lei"
               && Product.format(49.9, "EUR") == "€49,90", "\(Product.format(1145.95, "RON") ?? "")")
    }

    static func modelVariants() {
        let ranker = Ranker(maxResults: 20, useEmbeddings: false)
        func titles(_ query: String, _ items: [String]) -> [String] {
            ranker.rank(items.map { phone($0) }, for: QueryParser.parse(query)).ranked.map(\.product.title)
        }
        let cases = ["Husa Apple iPhone 15, silicon, negru", "Husa Apple iPhone 15 Pro, silicon",
                     "Husa Apple iPhone 15 Pro Max, MagSafe", "Husa iPhone 15 Plus transparenta",
                     "Husa protectie iPhone 15 / 15 Pro, TPU"]
        let plain = titles("iphone 15 case", cases)
        expect(Set(plain) == ["Husa Apple iPhone 15, silicon, negru", "Husa protectie iPhone 15 / 15 Pro, TPU"], "\(plain)")
        let pro = titles("iphone 15 pro case", cases)
        expect(Set(pro) == ["Husa Apple iPhone 15 Pro, silicon", "Husa protectie iPhone 15 / 15 Pro, TPU"], "\(pro)")
        let proMax = titles("husa iphone 15 pro max", cases)
        expect(proMax == ["Husa Apple iPhone 15 Pro Max, MagSafe"], "\(proMax)")

        let phones = ["Telefon mobil Samsung Galaxy S24, 8GB RAM, 128GB, Onyx Black", "Samsung Galaxy S24 Ultra 256GB",
                      "Samsung Galaxy S24 FE 128GB", "Galaxy S24 + 12/256 Black", "Samsung Galaxy S24+ 256GB"]
        let s24 = titles("galaxy s24", phones)
        expect(s24 == ["Telefon mobil Samsung Galaxy S24, 8GB RAM, 128GB, Onyx Black"], "\(s24)")
        let ultra = titles("samsung galaxy s24 ultra", phones)
        expect(ultra == ["Samsung Galaxy S24 Ultra 256GB"], "\(ultra)")

        expect(Ranker.isOtherVariant(TextMatch.Doc("iPhone 15 Pro"), model: QueryParser.parse("iphone 15").groups.first { $0.display == "15" }!, asked: []))
        // A size after the model is not a variant.
        expect(!Ranker.isOtherVariant(TextMatch.Doc("iPhone 15 128GB"), model: QueryParser.parse("iphone 15").groups.first { $0.display == "15" }!, asked: []))
    }

    static func differentSpecsNotMerged() {
        let a = TextMatch.Doc("Apple iPhone 15 128GB Black"), b = TextMatch.Doc("Apple iPhone 15 256GB Black")
        expect(!TextMatch.compatibleSpecs(a, b), "128GB vs 256GB")
        expect(TextMatch.compatibleSpecs(TextMatch.Doc("Galaxy S24 128GB Black"), TextMatch.Doc("Galaxy S24 8GB RAM 128GB Black")),
               "one title only omits a detail")
        expect(!TextMatch.compatibleSpecs(TextMatch.Doc("Samsung Galaxy S24 128GB"), TextMatch.Doc("Samsung Galaxy S23 128GB")))

        let out = Ranker(maxResults: 10, useEmbeddings: false).rank([
            phone("Telefon Apple iPhone 15, 128GB, 5G, Black", store: "eMAG"),
            phone("Telefon Apple iPhone 15, 256GB, 5G, Black", store: "CEL.ro", price: 3600),
        ], for: QueryParser.parse("iphone 15"))
        expect(out.ranked.count == 2, "two capacities are two products")
    }

    static func categoryPageIsNotAProduct() {
        // magazialucostica.ro/utilaje-gradina/drujbe-stihl.html describes itself like this (trimmed).
        let page = URL(string: "https://www.magazialucostica.ro/utilaje-gradina/drujbe-stihl.html")!
        let html = """
        <html><head><script type="application/ld+json">{"@context":"http://schema.org","@type":"Product",
        "url":"https://www.magazialucostica.ro/utilaje-gradina/drujbe-stihl.html","name":"Drujbe STIHL",
        "aggregateRating":{"@type":"AggregateRating","ratingValue":4.96,"ratingCount":91,"bestRating":5},
        "offers":{"@type":"AggregateOffer","highPrice":10299,"lowPrice":482.98,"priceCurrency":"RON"}}</script></head>
        <body><p>Drujbe STIHL</p></body></html>
        """
        let found = GenericShopParser.parse(html, pageURL: page)
        expect(found.isEmpty, "\(found.map(\.title))")

        // A real product page with a few sellers close in price stays a product.
        let productPage = URL(string: "https://www.shop.ro/drujba-stihl-ms-162.html")!
        let product = """
        <html><head><script type="application/ld+json">{"@context":"http://schema.org","@type":"Product",
        "url":"https://www.shop.ro/drujba-stihl-ms-162.html","name":"Drujba STIHL MS 162","image":"https://www.shop.ro/ms162.jpg",
        "offers":{"@type":"AggregateOffer","lowPrice":889,"highPrice":949,"offerCount":3,"priceCurrency":"RON"}}</script></head>
        <body></body></html>
        """
        let kept = GenericShopParser.parse(product, pageURL: productPage)
        expect(kept.map(\.title) == ["Drujba STIHL MS 162"] && kept.first?.price == 889, "\(kept.map(\.title))")
    }

    static func gridPricesReadRight() {
        // Cards shaped like flip.ro's (Tailwind classes, decimals in <sup>, instalments and savings before the price).
        func card(_ i: Int, _ name: String, _ whole: String, _ cents: String) -> String {
            """
            <a href="/magazin/samsung/\(name.lowercased().replacingOccurrences(of: " ", with: "-"))/\(i)/" class="flex flex-col bg-white">
             <div class="relative flex h-full gap-2"><div class="flex-1 relative flex"><img src="https://cdn.flip.ro/\(i).jpg" alt="\(name) - Ca nou"></div>
              <div class="flex flex-1 flex-col justify-between">
               <p class="text-sm">\(name)</p>
               <div class="text-[11px] font-normal" data-cy="phone-rates">24 rate de la <b>240<sup>29</sup> Lei/luna</b></div>
               <p class="text-[11px] font-normal">Economisesti <b>1.190 Lei vs Nou</b></p>
               <div class="flex justify-between items-center"><div class="flex cursor-pointer flex-col"><div class="flex items-baseline gap-2">
                <span data-cy="phone-price" class="text-sm font-bold leading-[1.2] text-red">\(whole)<sup>\(cents)</sup> Lei </span>
               </div></div><button class="btn">Adauga in cos</button></div>
              </div></div>
            </a>
            """
        }
        let html = "<html><body><div class=\"grid\">" + card(1, "Samsung Galaxy S25 Ultra 512 GB", "4.269", "99")
            + card(2, "Samsung Galaxy S24 Ultra 256 GB", "3.299", "99") + card(3, "Samsung Galaxy S22 128 GB", "1.139", "99")
            + "</div></body></html>"
        let found = GenericShopParser.parse(html, pageURL: URL(string: "https://flip.ro/magazin/samsung/")!)
        expect(found.count == 3, "\(found.count) products")
        expect(found.map(\.price) == [4269.99, 3299.99, 1139.99], "\(found.map(\.price))")

        expect(!GenericShopParser.isOldPriceClass("text-sm font-bold leading-[1.2] text-red"), "font-bold is not an old price")
        expect(!GenericShopParser.isOldPriceClass("price bolder"))
        for old in ["price-old", "old-price", "oldPrice", "product-price--old", "regular-price", "line-through text-gray",
                    "price_before", "compare-at-price", "was-price", "pret-vechi"] {
            expect(GenericShopParser.isOldPriceClass(old), old)
        }
        expect(GenericShopParser.parsePrice("4.269 99 Lei", defaultCurrency: nil)?.value == 4269.99, "decimals rendered apart")
        expect(!GenericShopParser.isPriceContext("24 rate de la 240,29 Lei/luna"))
        expect(!GenericShopParser.isPriceContext("Economisesti 1.190 Lei"))
        expect(GenericShopParser.isPriceContext("1.139,99 Lei"))
    }
}

/// The shops searched directly since 1.1 (fixtures: 4 cards cut from each shop's real search page).
enum NewShopTests {
    static func readsEachShop() throws {
        let cases: [(file: String, url: String, first: String, price: Double)] = [
            ("shop-carrefour", "https://carrefour.ro/catalogsearch/result/?q=cafea",
             "Cafea boabe, prajita, Davidoff Cafe Creme 500g", 69.75),
            ("shop-itgalaxy", "https://www.itgalaxy.ro/cauta/?q=laptop",
             "Laptop ASUS Vivobook S16", 3499.99),
            ("shop-noriel", "https://www.noriel.ro/catalogsearch/result/?q=lego",
             "LEGO® City - Furgoneta LEGO® (60500)", 111.99),
            ("shop-dedeman", "https://www.dedeman.ro/ro/catalogsearch/result/?q=drujba",
             "Fierastrau electric cu lant Bosch UniversalChain", 598.99),
        ]
        for c in cases {
            let found = GenericShopParser.parse(try fixture(c.file), pageURL: URL(string: c.url)!)
            expect(found.count == 4, "\(c.file): \(found.count) products")
            expect(found.first?.title.hasPrefix(c.first) == true, "\(c.file): \(found.first?.title ?? "none")")
            expect(found.first?.price == c.price, "\(c.file): price \(found.first?.price ?? 0)")
            expect(found.allSatisfy { $0.imageURL != nil && $0.price != nil && $0.url.scheme == "https" }, c.file)
        }
        // ITGalaxy shows "841 lei Reducere" (the discount) before the price.
        let it = GenericShopParser.parse(try fixture("shop-itgalaxy"), pageURL: URL(string: "https://www.itgalaxy.ro/cauta/?q=laptop")!)
        expect(it.allSatisfy { ($0.price ?? 0) > 1500 }, "discount badges are not prices: \(it.map(\.price))")
    }

    static func specialistShopsAskedOnlyAboutWhatTheySell() {
        func asked(_ shop: String, _ query: String) -> Bool {
            SiteSearchProvider.all.first { $0.name == shop }!.isRelevant(QueryParser.parse(query))
        }
        expect(asked("Noriel", "lego city") && asked("Noriel", "papusa barbie") && !asked("Noriel", "laptop asus"))
        expect(asked("ITGalaxy", "laptop asus") && asked("ITGalaxy", "placa video rtx 4060") && !asked("ITGalaxy", "cafea boabe"))
        expect(asked("Dedeman", "drujba stihl") && asked("Dedeman", "vopsea lavabila") && !asked("Dedeman", "iphone 15"))
        expect(asked("Carrefour", "cafea boabe") && asked("Carrefour", "laptop"), "a general shop is asked about everything")
        expect(!asked("Noriel", "carhartt"), "no product type: only general shops")
        // Every shop has a name in Settings and is searched by the engine.
        for site in SiteSearchProvider.sites {
            expect(SearchEngine.allSourceNames.contains(site.name), site.name)
            expect(!site.about.isEmpty && site.searchURL.contains("{q}"), site.name)
            expect(WebShopsProvider.skipDomains.contains(GenericShopParser.baseHost(URL(string: site.searchURL)!)),
                   "\(site.name) is not visited twice through the web round")
        }
    }

    static func skippedShopsAreHiddenAndNotAsked() async {
        struct Shop: ProductProvider {
            let name: String
            let region = "RO"
            let sells: Bool
            func isRelevant(_ query: SearchQuery) -> Bool { sells }
            func search(_ query: SearchQuery) async throws -> [Product] {
                precondition(sells, "a shop that doesn't sell this must not be asked")
                return [Product(title: "Casti wireless JBL", url: URL(string: "https://jbl.ro/1")!, imageURL: nil, price: 100,
                                currency: "RON", rating: 4.5, reviewCount: 10, store: name)]
            }
        }
        let engine = SearchEngine(providers: [Shop(name: "eMAG", sells: true), Shop(name: "Noriel", sells: false)])
        let r = await engine.search("casti wireless", options: .init(enabledSources: ["eMAG", "Noriel"], useAppleModel: false))
        expect(r.sources.first { $0.name == "Noriel" }?.state == .skipped)
        expect(r.sources.first { $0.name == "Noriel" }?.state.isHidden == true)
        expect(r.products.count == 1)
    }

    /// The web round hands over products as each shop is read; the engine shows them before the round ends.
    static func webRoundStreams() async {
        struct StreamingWeb: ProductProvider {
            let name = "Web"
            let region = "WEB"
            func search(_ query: SearchQuery) async throws -> [Product] { try await search(query, progress: { _ in }) }
            func search(_ query: SearchQuery, progress: @escaping @Sendable ([Product]) async -> Void) async throws -> [Product] {
                var all: [Product] = []
                for i in 1...3 {
                    try await Task.sleep(for: .milliseconds(700))
                    all.append(Product(title: "Casti wireless model \(i)", url: URL(string: "https://shop\(i).ro/p")!, imageURL: nil,
                                       price: 100, currency: "RON", rating: 4.5, reviewCount: 50, store: "shop\(i).ro"))
                    await progress(all)
                }
                return all
            }
        }
        final class Box: @unchecked Sendable {
            let lock = NSLock()
            var counts: [Int] = []
            func add(_ n: Int) { lock.lock(); counts.append(n); lock.unlock() }
        }
        let box = Box()
        let engine = SearchEngine(providers: [StreamingWeb()])
        let final = await engine.search("casti wireless", options: .init(enabledSources: ["Web"], useAppleModel: false)) { partial in
            box.add(partial.products.count)
        }
        expect(box.counts.starts(with: [1, 2]) && box.counts == box.counts.sorted(), "shown while the round runs: \(box.counts)")
        expect(final.products.count == 3 && !final.isPartial)
    }
}

/// Failures from the 160-search live run, reproduced offline.
extension AccuracyTests {
    static func liveRunFixes() {
        let ranker = Ranker(maxResults: 20, useEmbeddings: false)
        func titles(_ query: String, _ items: [String]) -> [String] {
            ranker.rank(items.map { phone($0) }, for: QueryParser.parse(query)).ranked.map(\.product.title)
        }
        // "Pro" before the number: AirPods Pro 2.
        let pods = titles("airpods pro 2", ["Apple AirPods Pro 2 (USB-C), MagSafe", "Apple AirPods Pro (2nd generation) with MagSafe Case",
                                            "Apple AirPods Max, Midnight", "Apple AirPods 4 with ANC",
                                            "Casti In-Ear CMF Buds Pro 2 by Nothing", "Formula de lapte Nestle NAN Supreme Pro 2, 800g"])
        expect(Set(pods) == ["Apple AirPods Pro 2 (USB-C), MagSafe", "Apple AirPods Pro (2nd generation) with MagSafe Case"], "\(pods)")

        // "8" in "(8/128GB)" is RAM, not the Pixel 8; a case "for Pixel 8" comes after the phone.
        let pixel = titles("pixel 8", ["Google Pixel 8a 5G (8/128GB) Portelan", "Google Pixel 8 128GB Obsidian",
                                       "OtterBox Defender Series Case for Google Pixel 8", "Google Pixel 8 Pro 256GB"])
        expect(pixel.first == "Google Pixel 8 128GB Obsidian" && !pixel.contains { $0.contains("8a") || $0.contains("8 Pro") }, "\(pixel)")

        // MacBook Air is not MacBook Pro.
        let air = titles("macbook air m2", ["Apple MacBook Pro 13 2022, M2 8 Cores, 8 GB", "Apple MacBook Air 13 M2 8GB 256GB Midnight"])
        expect(air == ["Apple MacBook Air 13 M2 8GB 256GB Midnight"], "\(air)")

        // Refurbished shops don't write "telefon"; a case still isn't a phone.
        let refurb = titles("telefon samsung reconditionat", ["Samsung Galaxy S22 (8GB/128GB) Phantom Black Refurbished Grade A",
                                                              "Samsung Galaxy Z Flip 6 5G (12/512GB) Mint Reconditionat",
                                                              "Husa Samsung Galaxy S22 reconditionat"])
        expect(Set(refurb) == ["Samsung Galaxy S22 (8GB/128GB) Phantom Black Refurbished Grade A",
                               "Samsung Galaxy Z Flip 6 5G (12/512GB) Mint Reconditionat"], "\(refurb)")

        // "Placă grafică" is a graphics card; RTX 4060 Ti is another card.
        let gpu = titles("placa video rtx 4060", ["Inno 3D GeForce RTX 4060 8GB GDDR6 Placa Grafica", "Placa video Gigabyte RTX 4060 Ti 8GB"])
        expect(gpu == ["Inno 3D GeForce RTX 4060 8GB GDDR6 Placa Grafica"], "\(gpu)")

        // Sizes are not models: "monitor lg 27" keeps LG's 27-inch models.
        let lg = titles("monitor lg 27", ["Monitor LED LG 27MS500, 27 inch, Full HD", "Monitor LG UltraGear 27GR75Q 27 inch QHD"])
        expect(lg.count == 2, "\(lg)")
    }
}

extension AccuracyTests {
    /// The same link twice (two pages of one shop list it) is shown once, with the most complete details.
    static func sameLinkShownOnce() {
        var bare = phone("Drip Coffee Bags 10 x 10 g Colombia", store: "kfea.ro", price: 45)
        bare.price = nil
        bare.imageURL = nil
        let full = phone("Drip Coffee Bags 10 x 10 g Colombia", store: "kfea.ro", price: 45)
        let r = Ranker(maxResults: 10, useEmbeddings: false).rank([bare, full], for: QueryParser.parse("coffee drip bags")).ranked
        expect(r.count == 1 && r.first?.product.price == 45, "\(r.map { ($0.product.title, $0.product.price as Any) })")
    }
}

extension AccuracyTests {
    /// Samsung's own "Galaxy S24 | S24+" page has no price and no picture: it goes after real listings.
    static func incompleteListingsLast() {
        var page = phone("Samsung Galaxy S24 | S24+", store: "samsung.com")
        page.price = nil
        page.imageURL = nil
        let r = Ranker(maxResults: 10, useEmbeddings: false)
            .rank([page, phone("Samsung Galaxy S24 128GB Onyx Black", store: "eMAG", price: 3499)], for: QueryParser.parse("galaxy s24")).ranked
        expect(r.last?.product.store == "samsung.com" && r.count == 2, "\(r.map(\.product.store))")
        expect(SearchEngine.Options().perSourceTimeout <= .seconds(8), "no source holds the results longer than 8 s")
    }
}

extension AccuracyTests {
    /// CEL.ro answers scripts with a captcha plus a sidebar of the same products for every search: that is a
    /// blocked shop, not 34 results.
    static func captchaIsBlocked() {
        let gate = """
        <html><body><form action="/cauta/casti+jbl/&amp;check=x" method="post">
        <div class="g-recaptcha" data-sitekey="k" action="celcaptcha" data-callback="onCaptchaOk"></div></form>
        <div class="productListing-tot"><a href="/filament-petg"><img src="/f.jpg">Filament PETG Smart Print negru 1kg</a>
        <span class="price">70 lei</span></div></body></html>
        """
        expect(ParseUtil.isCaptchaGate(gate))
        expect(!ParseUtil.isCaptchaGate(try! fixture("emag")), "a normal results page is not a gate")
        expect(!ParseUtil.isCaptchaGate(try! fixture("product-kfea")))
        expect(ParseUtil.isCaptchaGate("<html><head><title>Just a moment...</title></head><script>window._cf_chl_opt={}</script></html>"))
        // A normal shop page behind Cloudflare carries its bot-detection script: still a normal page.
        expect(!ParseUtil.isCaptchaGate("<html><title>Lego City</title><script>var a=document.createElement('script');a.src='/cdn-cgi/challenge-platform/scripts/jsd/main.js'</script></html>"))
    }
}

extension AccuracyTests {
    /// Price-history and comparison sites are not shops: never read them (pretistoric.ro, istoric-preturi.info
    /// turned up as "offers" in a live run).
    static func comparatorsAreNotShops() {
        let urls = ["https://pretistoric.ro/produs/laptop-asus-vivobook-s16-548685",
                    "https://www.istoric-preturi.info/pd/73807191/60479_7235/lego-city-duba",
                    "https://www.pricy.ro/productdetails/x", "https://www.skroutz.ro/s/23724606/stanley.html",
                    "https://8a.ro/sticla-termica-stanley-flowstate"].map { URL(string: $0)! }
        let picked = WebShopsProvider.pickShops(urls).compactMap(\.host)
        expect(picked == ["8a.ro"], "\(picked)")
    }
}

extension AccuracyTests {
    /// "pixel 10" names the phone: "SPIDERCASE Magnetic for Google Pixel 10/Pixel 10 Pro Case" is not it.
    static func bareDeviceNameMeansDevice() {
        let items = [phone("Google Pixel 10 128GB Obsidian", store: "eMAG", price: 3999),
                     phone("SPIDERCASE Magnetic for Google Pixel 10/Pixel 10 Pro Case", store: "Amazon.de", price: 90),
                     phone("Folie sticla Google Pixel 10, tempered glass", store: "eMAG", price: 30)]
        let r = Ranker(maxResults: 10, useEmbeddings: false).rank(items, for: QueryParser.parse("pixel 10")).ranked
        expect(r.map(\.product.price) == [3999], "\(r.map(\.product.title))")
        let cases = Ranker(maxResults: 10, useEmbeddings: false).rank(items, for: QueryParser.parse("husa pixel 10")).ranked
        expect(cases.contains { $0.product.price == 90 }, "asking for a case still finds cases")
    }
}

extension AccuracyTests {
    /// Apple's model answered "PRODUCT: iphone 13 reconditioned" and no title says that: a model name is not a type.
    static func modelNameIsNotAType() {
        let base = QueryParser.parse("iphone 13 reconditionat")
        let q = AppleQueryInterpreter.merge(base, modelOutput: "PRODUCT: iphone 13 reconditioned\nFEATURES: refurbished")
        expect(q.productType?.display == "phone", "\(q.productType?.display ?? "-")")
        let r = Ranker(maxResults: 10, useEmbeddings: false)
            .rank([phone("iPhone 13 128GB red recondiționat", store: "eMAG", price: 1500)], for: q).ranked
        expect(r.count == 1, "the refurbished iPhone 13 is found")
    }
}

extension AccuracyTests {
    /// "sony wh-1000xm5" names no product type but ITGalaxy sells it; "lego 60479" is Noriel's.
    static func brandsRouteSpecialistShops() {
        func asked(_ q: String) -> [String] { SiteSearchProvider.all.filter { $0.isRelevant(QueryParser.parse(q)) }.map(\.name) }
        expect(asked("sony wh-1000xm5").contains("ITGalaxy"), "\(asked("sony wh-1000xm5"))")
        expect(asked("lego 60479").contains("Noriel") && !asked("lego 60479").contains("ITGalaxy"), "\(asked("lego 60479"))")
        expect(asked("makita dhp485").contains("Dedeman"))
        expect(asked("pixel 10").contains("ITGalaxy"), "a phone model is electronics")
        expect(!asked("cafea boabe lavazza").contains("ITGalaxy") && !asked("cafea boabe lavazza").contains("Noriel"))
    }
}

