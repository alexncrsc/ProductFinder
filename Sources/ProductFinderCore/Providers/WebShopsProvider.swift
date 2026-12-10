import Foundation
import SwiftSoup

/// "Search every shop, like a normal web search": queries web search engines (organic results only: ads are
/// dropped), visits every online shop that comes up, and reads its products with `GenericShopParser`.
/// When a shop's page is not a listing for the query (e.g. its home page), the shop's own search is used.
public struct WebShopsProvider: ProductProvider {
    public static let sourceName = "Web"
    public let name = WebShopsProvider.sourceName
    public let region = "WEB"
    let client: HTTPClient
    let pageClient: HTTPClient
    /// Shops visited per search.
    let maxShops: Int
    /// Hard budget for the whole web round (search engines + shops); whatever arrived by then is used.
    let budget: Duration

    public init(client: HTTPClient = .shared, pageClient: HTTPClient = HTTPClient(timeout: 5), maxShops: Int = 14, budget: Duration = .milliseconds(7500)) {
        self.client = client
        self.pageClient = pageClient
        self.maxShops = maxShops
        self.budget = budget
    }

    /// Covered by dedicated sources, not shops, or blocking: never worth a visit.
    static let skipDomains: Set<String> = [
        "emag.ro", "cel.ro", "auchan.ro", "amazon.de", "amazon.com", "amazon.co.uk", "amazon.fr", "amazon.it", "amazon.es",
        "wikipedia.org", "youtube.com", "facebook.com", "instagram.com", "tiktok.com", "pinterest.com", "reddit.com",
        "twitter.com", "x.com", "linkedin.com", "quora.com", "medium.com", "trustpilot.com", "tripadvisor.com",
        "olx.ro", "okazii.ro", "compari.ro", "price.ro", "pricerunner.com", "idealo.de", "geizhals.de", "google.com",
        "bing.com", "duckduckgo.com", "yahoo.com", "microsoft.com", "apple.com", "wikihow.com", "dexonline.ro",
        "rtings.com", "techradar.com", "cnet.com", "pcmag.com", "theverge.com", "wired.com", "tomsguide.com",
        "nytimes.com", "forbes.com", "digi24.ro", "hotnews.ro", "adevarul.ro", "libertatea.ro", "stirileprotv.ro",
        "mobilissimo.ro", "playtech.ro", "go4it.ro", "ebay.com", "ebay.de", "etsy.com", "aliexpress.com", "temu.com",
        "pcgarage.ro", "flanco.ro", "altex.ro", "mediagalaxy.ro", "decathlon.ro", "notino.ro", "vexio.ro",
        "carrefour.ro", "dedeman.ro", "noriel.ro", "itgalaxy.ro",
        // Price comparators and price-history sites: not shops, and their data is theirs.
        "pricy.ro", "xprice.ro", "istoric-preturi.info", "pretistoric.ro", "skroutz.ro", "shopmania.ro",
        "cumpar.ro", "pricespy.co.uk", "camelcamelcamel.com", "keepa.com",
        "soundguys.com", "gsmarena.com", "notebookcheck.net",
    ]
    static let skipPathWords = ["/blog", "/forum", "/news", "/stiri", "/articol", "/article", "/review", "/wiki", "/video", "/tag/", "/author/"]

    public func search(_ query: SearchQuery) async throws -> [Product] {
        try await search(query, progress: { _ in })
    }

    private enum Event: Sendable {
        case links(engine: Int, [URL]?)
        case shop([Product])
        case deadline
    }

    /// Recent search-engine answers, so refining or repeating a search skips straight to the shops.
    private static let linkCache = LinkCache()

    /// Asks DuckDuckGo and Bing at once and starts visiting shops as soon as the first one answers; `progress`
    /// receives everything read so far after each shop. Whatever arrived by the deadline is returned.
    public func search(_ query: SearchQuery, progress: @escaping @Sendable ([Product]) async -> Void) async throws -> [Product] {
        let ro = query.storeQueryRO.isEmpty ? query.raw : query.storeQueryRO
        let en = query.storeQueryEN.isEmpty ? query.raw : query.storeQueryEN
        let terms = query.groups.flatMap { $0.forms }
        let q = query.storeQueryRO
        let pageClient = self.pageClient, budget = self.budget, maxShops = self.maxShops
        let cacheKey = ro + "|" + en
        let cached = await Self.linkCache.get(cacheKey)

        let outcome: (products: [Product], enginesWorked: Bool, links: [[URL]]) = await withTaskGroup(of: Event.self) { group in
            group.addTask { try? await Task.sleep(for: budget); return .deadline }
            var engineCount: Int
            if let cached {
                engineCount = 1
                group.addTask { .links(engine: 0, cached) }
            } else {
                engineCount = 2
                // Romanian shops + international ones; either engine can fail.
                group.addTask { .links(engine: 0, try? await self.duckDuckGo(ro + " pret")) }
                group.addTask { .links(engine: 1, try? await self.bing(en == ro ? ro + " buy" : en + " buy online")) }
            }
            var enginesDone = 0, enginesWorked = 0, started = 0, read = 0
            var braveTried = cached != nil
            var visited = Set<String>()
            var leftovers: [URL] = []
            var answers: [[URL]] = []
            var all: [Product] = []
            loop: for await event in group {
                switch event {
                case .deadline:
                    break loop
                case .links(_, let urls):
                    enginesDone += 1
                    if let urls {
                        enginesWorked += 1
                        answers.append(urls)
                        // The first engine to answer fills half the visits; the rest go to the other one.
                        let quota = enginesDone < engineCount ? max(1, maxShops / 2) : maxShops - started
                        var taken = 0
                        for u in Self.pickShops(urls) {
                            let base = GenericShopParser.baseHost(u)
                            guard !visited.contains(base) else { continue }
                            if taken < quota && started < maxShops {
                                visited.insert(base); taken += 1; started += 1
                                group.addTask { .shop(await Self.readShop(u, query: q, terms: terms, client: pageClient)) }
                            } else {
                                leftovers.append(u)
                            }
                        }
                    }
                    if enginesDone == engineCount {
                        // One engine failed or gave few shops: use the other's remaining links.
                        for u in leftovers where started < maxShops {
                            let base = GenericShopParser.baseHost(u)
                            guard !visited.contains(base) else { continue }
                            visited.insert(base); started += 1
                            group.addTask { .shop(await Self.readShop(u, query: q, terms: terms, client: pageClient)) }
                        }
                        leftovers = []
                        if started == 0 && !braveTried {
                            braveTried = true
                            engineCount += 1
                            group.addTask { .links(engine: 2, try? await self.brave(ro + " pret")) }
                        }
                    }
                case .shop(let items):
                    read += 1
                    if !items.isEmpty {
                        all += items
                        await progress(all)
                    }
                }
                if enginesDone == engineCount && read == started { break loop }
            }
            group.cancelAll()
            return (all, enginesWorked > 0, answers)
        }
        if cached == nil, outcome.enginesWorked {
            await Self.linkCache.set(cacheKey, Self.interleave(outcome.links))
        }
        if !outcome.enginesWorked && cached == nil { throw FetchError.blocked("search engines") }
        return outcome.products
    }

    static func interleave(_ lists: [[URL]]) -> [URL] {
        var merged: [URL] = []
        for i in 0..<(lists.map(\.count).max() ?? 0) {
            for l in lists where i < l.count { merged.append(l[i]) }
        }
        return merged
    }

    /// One URL per shop, skipping non-shops; deeper URLs (category / search / product) beat home pages.
    static func pickShops(_ urls: [URL]) -> [URL] {
        var byShop: [String: URL] = [:]
        var order: [String] = []
        for u in urls {
            guard u.scheme == "https" || u.scheme == "http", let host = u.host?.lowercased() else { continue }
            let base = GenericShopParser.baseHost(u)
            if skipDomains.contains(base) || skipDomains.contains(host) { continue }
            if host.hasSuffix(".gov") || host.hasSuffix(".gov.ro") || host.hasSuffix(".edu") { continue }
            let path = u.path.lowercased()
            if skipPathWords.contains(where: { path.contains($0) }) || path.hasSuffix(".pdf") { continue }
            let https = URL(string: u.absoluteString.replacingOccurrences(of: "http://", with: "https://")) ?? u
            if let existing = byShop[base] {
                if existing.path.count <= 1 && https.path.count > 1 { byShop[base] = https }
            } else {
                byShop[base] = https; order.append(base)
            }
        }
        return order.compactMap { byShop[$0] }
    }

    func duckDuckGo(_ q: String) async throws -> [URL] {
        var c = URLComponents(string: "https://html.duckduckgo.com/html/")!
        c.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "kl", value: "ro-ro")]
        let html = try await client.html(c.url!, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8", attempts: 1)
        return try Self.parseDuckDuckGo(html)
    }

    static func parseDuckDuckGo(_ html: String) throws -> [URL] {
        let doc = try SwiftSoup.parse(html)
        var out: [URL] = []
        for r in try doc.select("div.result, div.web-result") {
            let cls = (try? r.className()) ?? ""
            if cls.contains("result--ad") || cls.contains("sponsored") { continue }   // ads
            guard let a = try r.select("a.result__a").first() else { continue }
            var href = try a.attr("href")
            // Redirect form: //duckduckgo.com/l/?uddg=<encoded url>
            if href.contains("uddg="), let c = URLComponents(string: href.hasPrefix("//") ? "https:" + href : href),
               let u = c.queryItems?.first(where: { $0.name == "uddg" })?.value { href = u }
            if href.contains("duckduckgo.com/y.js") || href.contains("ad_provider") { continue }
            if let u = URL(string: href), u.host != nil { out.append(u) }
        }
        return out
    }

    func bing(_ q: String) async throws -> [URL] {
        var c = URLComponents(string: "https://www.bing.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "count", value: "20")]
        let html = try await client.html(c.url!, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8", attempts: 1)
        return try Self.parseBing(html)
    }

    static func parseBing(_ html: String) throws -> [URL] {
        let doc = try SwiftSoup.parse(html)
        var out: [URL] = []
        // li.b_algo = organic results; ads live in li.b_ad and are never read.
        for r in try doc.select("li.b_algo") {
            guard let a = try r.select("h2 a[href]").first() else { continue }
            let href = try a.attr("href")
            if let u = decodeBing(href) ?? URL(string: href), u.host != nil, !(u.host ?? "").hasSuffix("bing.com") { out.append(u) }
        }
        return out
    }

    /// bing.com/ck/a?…&u=a1<base64url of the real URL>&…
    static func decodeBing(_ href: String) -> URL? {
        guard href.contains("bing.com/ck/a"), let c = URLComponents(string: href),
              var v = c.queryItems?.first(where: { $0.name == "u" })?.value, v.hasPrefix("a1") else { return nil }
        v.removeFirst(2)
        v = v.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while v.count % 4 != 0 { v += "=" }
        guard let d = Data(base64Encoded: v), let s = String(data: d, encoding: .utf8) else { return nil }
        return URL(string: s)
    }

    func brave(_ q: String) async throws -> [URL] {
        var c = URLComponents(string: "https://search.brave.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: q)]
        let html = try await client.html(c.url!, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8", attempts: 1)
        let doc = try SwiftSoup.parse(html)
        var out: [URL] = []
        for r in try doc.select("div.snippet[data-type=web]") {
            if ((try? r.className()) ?? "").contains("ad") { continue }
            if let href = try r.select("a[href^=http]").first()?.attr("href"), let u = URL(string: href) { out.append(u) }
        }
        return out
    }

    // MARK: Reading one shop

    static func readShop(_ url: URL, query: String, terms: [String], client: HTTPClient) async -> [Product] {
        guard let html = try? await client.html(url, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8", attempts: 1),
              !ParseUtil.isCaptchaGate(html) else { return [] }
        var products = GenericShopParser.parse(html, pageURL: url)
        // Not a listing for what the user wants (home page, unrelated category)? Use the shop's own search.
        let relevant = products.filter { p in
            let doc = TextMatch.Doc(p.title)
            return terms.contains { doc.has($0) }
        }
        if relevant.count < 3, let searchURL = shopSearchURL(html: html, pageURL: url, query: query),
           let html2 = try? await client.html(searchURL, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8", attempts: 1),
           !ParseUtil.isCaptchaGate(html2) {
            let found = GenericShopParser.parse(html2, pageURL: searchURL)
            if !found.isEmpty { products = found + products.filter { p in relevant.contains(p) } }
        }
        return Array(products.prefix(40))
    }

    /// The shop's own search page, from its search form, or from the e-commerce platform it runs on.
    static func shopSearchURL(html: String, pageURL: URL, query: String) -> URL? {
        guard let root = URL(string: "https://\(pageURL.host ?? "")/") else { return nil }
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))) ?? query
        let lower = html.prefix(400_000).lowercased()
        // 1. The site's own search form (works for any platform).
        if let doc = try? SwiftSoup.parse(html, pageURL.absoluteString) {
            for form in (try? doc.select("form").array()) ?? [] {
                let action = (try? form.attr("action")) ?? ""
                let method = ((try? form.attr("method")) ?? "get").lowercased()
                guard method != "post" else { continue }
                guard let input = try? form.select("input[type=search], input[name=q], input[name=s], input[name=search], input[name=query], input[name=keyword], input[name=searchTerm], input[name=term], input[name=text]").first(),
                      let name = try? input.attr("name"), !name.isEmpty else { continue }
                var hidden = ""
                for h in (try? form.select("input[type=hidden]").array()) ?? [] {
                    if let n = try? h.attr("name"), !n.isEmpty, let v = try? h.attr("value") {
                        hidden += "&\(n)=\(v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
                    }
                }
                let target = action.isEmpty ? pageURL.absoluteString : action
                guard let base = ParseUtil.absoluteURL(target, base: pageURL.absoluteString),
                      GenericShopParser.baseHost(base) == GenericShopParser.baseHost(pageURL) else { continue }
                let sep = base.absoluteString.contains("?") ? "&" : "?"
                return URL(string: base.absoluteString + sep + "\(name)=\(q)" + hidden)
            }
        }
        // 2. Known platforms.
        if lower.contains("cdn.shopify.com") || lower.contains("shopify.theme") { return URL(string: root.absoluteString + "search?q=\(q)&type=product") }
        if lower.contains("woocommerce") || lower.contains("wp-content") { return URL(string: root.absoluteString + "?s=\(q)&post_type=product") }
        if lower.contains("prestashop") { return URL(string: root.absoluteString + "index.php?controller=search&s=\(q)") }
        if lower.contains("route=common") || lower.contains("catalog/view/theme") { return URL(string: root.absoluteString + "index.php?route=product/search&search=\(q)") }
        if lower.contains("mage/") || lower.contains("magento") { return URL(string: root.absoluteString + "catalogsearch/result/?q=\(q)") }
        return nil
    }
}

/// Search-engine answers for 10 minutes.
actor LinkCache {
    private var entries: [String: (date: Date, urls: [URL])] = [:]
    func get(_ key: String) -> [URL]? {
        guard let e = entries[key], Date().timeIntervalSince(e.date) < 600, !e.urls.isEmpty else { return nil }
        return e.urls
    }
    func set(_ key: String, _ urls: [URL]) {
        if entries.count > 50 { entries = entries.filter { Date().timeIntervalSince($0.value.date) < 600 } }
        entries[key] = (Date(), urls)
    }
}
