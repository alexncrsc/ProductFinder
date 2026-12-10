import Foundation
import SwiftSoup

/// Reads products from the page of ANY online shop, without shop-specific code. Three layers, best first:
///  1. schema.org JSON-LD (`Product`, `ItemList`, `@graph`): what shops publish for Google; has ratings.
///  2. schema.org microdata (`itemtype=…/Product`).
///  3. Product-grid detection: repeated blocks holding a link, an image and a price (WooCommerce, Shopify,
///     PrestaShop, OpenCart, Magento and custom shops all look like this).
public enum GenericShopParser {
    public static func parse(_ html: String, pageURL: URL) -> [Product] {
        guard let doc = try? SwiftSoup.parse(html, pageURL.absoluteString) else { return [] }
        let store = storeName(pageURL)
        let defaultCurrency = (pageURL.host ?? "").hasSuffix(".ro") ? "RON" : nil
        var found = jsonLD(doc, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency)
        if found.count < 2 { found += microdata(doc, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency) }
        if found.count < 2 { found += grid(doc, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency) }
        // Only real offers: a product page of another site, a URL on this shop, and a usable title.
        let host = baseHost(pageURL)
        found = found.filter { baseHost($0.url) == host && $0.title.count >= 6 && $0.url.scheme == "https" }
        return dedupeByURL(found)
    }

    /// "www.kfea.ro" → "kfea.ro"
    public static func storeName(_ url: URL) -> String {
        var h = (url.host ?? "").lowercased()
        for p in ["www.", "shop.", "magazin.", "store."] where h.hasPrefix(p) { h.removeFirst(p.count) }
        return h
    }

    static func baseHost(_ url: URL) -> String {
        let parts = (url.host ?? "").lowercased().split(separator: ".")
        return parts.suffix(2).joined(separator: ".")
    }

    // MARK: - 1. JSON-LD

    static func jsonLD(_ doc: Document, pageURL: URL, store: String, defaultCurrency: String?) -> [Product] {
        var out: [Product] = []
        let scripts = (try? doc.select("script[type=application/ld+json]")) ?? Elements()
        var nodes: [[String: Any]] = []
        for s in scripts {
            // Many shops (eMAG among them) put raw line breaks inside JSON strings, which strict JSON forbids.
            let raw = s.data().trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"[\u0000-\u001F]"#, with: " ", options: .regularExpression)
            guard let d = raw.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) else { continue }
            collect(obj, into: &nodes)
        }
        let products = nodes.filter { isType($0["@type"], "Product") || isType($0["@type"], "ProductGroup") }
        for n in products {
            if isListingSummary(n, pageURL: pageURL) { continue }
            guard var p = product(from: n, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency) else { continue }
            // A lone Product on a page without its own url is the page itself.
            if n["url"] == nil && products.count > 1 && (n["offers"] as? [String: Any])?["url"] == nil { continue }
            if p.title.isEmpty { continue }
            p.title = ParseUtil.clean(p.title)
            out.append(p)
        }
        return out
    }

    /// A category page describing itself as one "Product" whose AggregateOffer spans all its items ("Drujbe STIHL",
    /// 482–10,299 lei, 91 ratings): that is the listing, not a product. The page's real cards are read instead.
    static func isListingSummary(_ n: [String: Any], pageURL: URL) -> Bool {
        guard let o = n["offers"] as? [String: Any], isType(o["@type"], "AggregateOffer") else { return false }
        let count = number(o["offerCount"]) ?? 0
        let wideRange: Bool = {
            guard let low = number(o["lowPrice"]), let high = number(o["highPrice"]), low > 0 else { return false }
            return high > low * 2
        }()
        guard wideRange || count >= 10 else { return false }
        guard let u = string(n["url"]).flatMap({ ParseUtil.absoluteURL($0, base: pageURL.absoluteString) }) else { return true }
        return u.path == pageURL.path
    }

    private static func collect(_ obj: Any, into nodes: inout [[String: Any]]) {
        if let arr = obj as? [Any] { arr.forEach { collect($0, into: &nodes) }; return }
        guard let d = obj as? [String: Any] else { return }
        nodes.append(d)
        for key in ["@graph", "itemListElement", "item", "mainEntity", "hasVariant"] {
            if let v = d[key] { collect(v, into: &nodes) }
        }
    }

    private static func isType(_ t: Any?, _ name: String) -> Bool {
        if let s = t as? String { return s == name || s.hasSuffix("/" + name) }
        if let a = t as? [Any] { return a.contains { isType($0, name) } }
        return false
    }

    private static func string(_ v: Any?) -> String? {
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        if let a = v as? [Any] { return a.lazy.compactMap { string($0) }.first }
        if let d = v as? [String: Any] { return string(d["url"] ?? d["contentUrl"] ?? d["@id"] ?? d["name"]) }
        return nil
    }

    private static func number(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return ParseUtil.price(s) }
        return nil
    }

    static func product(from n: [String: Any], pageURL: URL, store: String, defaultCurrency: String?) -> Product? {
        let title = string(n["name"]) ?? ""
        var offers: [[String: Any]] = []
        if let o = n["offers"] as? [String: Any] {
            offers = [o]
            if let inner = o["offers"] as? [[String: Any]] { offers += inner }   // AggregateOffer
        } else if let o = n["offers"] as? [[String: Any]] { offers = o }
        let offer = offers.first ?? [:]
        let urlString = string(n["url"]) ?? string(offer["url"]) ?? pageURL.absoluteString
        guard let url = ParseUtil.absoluteURL(urlString, base: pageURL.absoluteString) else { return nil }
        let price = offers.lazy.compactMap { number($0["price"]) ?? number($0["lowPrice"]) }.first { $0 > 0 }
        let currency = (offers.lazy.compactMap { string($0["priceCurrency"]) }.first ?? defaultCurrency)?.uppercased()
        let availability = offers.compactMap { string($0["availability"])?.lowercased() }
        let inStock = availability.isEmpty || availability.contains { !$0.contains("outofstock") && !$0.contains("discontinued") && !$0.contains("soldout") }
        let rating = n["aggregateRating"] as? [String: Any]
        var ratingValue = number(rating?["ratingValue"])
        if let best = number(rating?["bestRating"]), best > 0, best != 5, let r = ratingValue { ratingValue = r / best * 5 }
        let reviews = number(rating?["reviewCount"]) ?? number(rating?["ratingCount"])
        var name = ParseUtil.clean(decodeEntities(title))
        if let brand = string((n["brand"] as? [String: Any])?["name"] ?? n["brand"]), !brand.isEmpty,
           !TextMatch.fold(name).contains(TextMatch.fold(brand)), brand.count < 30 {
            name = brand + " " + name
        }
        return Product(
            title: name, url: url,
            imageURL: string(n["image"]).flatMap { ParseUtil.absoluteURL($0, base: pageURL.absoluteString) },
            price: price, currency: price == nil ? nil : (currency == "LEI" ? "RON" : currency),
            rating: (ratingValue ?? 0) > 0 ? min(5, ratingValue!) : nil,
            reviewCount: reviews.map { Int($0) },
            store: store, category: string(n["category"]), inStock: inStock,
            // eMAG puts the barcode in "mpn": 8–14 digits is a GTIN whatever the field is called.
            gtin: ["gtin13", "gtin", "gtin12", "gtin14", "gtin8", "ean"].lazy.compactMap { string(n[$0]) ?? string(offer[$0]) }.first
                ?? string(n["mpn"]).flatMap { $0.range(of: #"^\d{8,14}$"#, options: .regularExpression) != nil ? $0 : nil },
            mpn: string(n["mpn"]))
    }

    private static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return (try? Entities.unescape(s)) ?? s
    }

    // MARK: - 2. Microdata

    static func microdata(_ doc: Document, pageURL: URL, store: String, defaultCurrency: String?) -> [Product] {
        var out: [Product] = []
        let items = (try? doc.select("[itemtype~=(?i)schema.org/Product$]")) ?? Elements()
        for el in items {
            func prop(_ name: String) -> Element? { try? el.select("[itemprop=\(name)]").first() }
            func value(_ e: Element?) -> String {
                guard let e else { return "" }
                for a in ["content", "href", "src", "data-src"] { if let v = try? e.attr(a), !v.isEmpty { return v } }
                return (try? e.text()) ?? ""
            }
            let title = ParseUtil.clean(value(prop("name")))
            let href = value(prop("url")).isEmpty ? ((try? el.select("a[href]").first()?.attr("href")) ?? "") : value(prop("url"))
            guard !title.isEmpty, let url = ParseUtil.absoluteURL(href.isEmpty ? pageURL.absoluteString : href, base: pageURL.absoluteString) else { continue }
            let price = ParseUtil.price(value(prop("price")))
            let currency = value(prop("priceCurrency")).uppercased()
            let avail = value(prop("availability")).lowercased()
            let rating = ParseUtil.firstNumber(value(prop("ratingValue")))
            let reviews = ParseUtil.count(value(prop("reviewCount")).isEmpty ? value(prop("ratingCount")) : value(prop("reviewCount")))
            out.append(Product(
                title: title, url: url,
                imageURL: ParseUtil.absoluteURL(value(prop("image")), base: pageURL.absoluteString),
                price: price, currency: price == nil ? nil : (currency.isEmpty ? defaultCurrency : currency),
                rating: rating.flatMap { $0 > 0 && $0 <= 5 ? $0 : nil }, reviewCount: reviews,
                store: store, isSponsored: ParseUtil.looksSponsored(el),
                inStock: !(avail.contains("outofstock") || avail.contains("soldout"))))
        }
        return out
    }

    // MARK: - 3. Product grid

    private static let priceRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:(\d{1,3}(?:[.\s ]\d{3})*(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)\s*(lei|ron|€|eur|\$|usd|£|gbp)(?![\p{L}]))|(?:(€|\$|£|lei|ron)\s*(\d{1,3}(?:[.,\s]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?))"#)
    private static let oldPriceTags: Set<String> = ["del", "s", "strike"]
    /// Class words of a crossed-out price, matched as whole class parts ("price-old", "oldPrice") so Tailwind's
    /// "font-bold" is not an old price.
    private static let oldPriceClassWords = ["old", "regular", "before", "vechi", "compare", "was", "strike", "crossed", "recommended", "rrp"]
    private static let oldPriceClassPhrases = ["list-price", "full-price", "pret-intreg", "pret-initial", "initial-price", "line-through"]
    private static let notTitles = ["adauga in cos", "add to cart", "cumpara", "buy now", "vezi detalii", "detalii", "read more", "select options", "alege optiunile", "quick view", "compara", "favorite", "wishlist", "add to wishlist", "in stoc", "stoc epuizat"]

    struct ParsedPrice { let value: Double; let currency: String? }

    /// Instalments, savings and per-unit prices are not the price: "24 rate de la 240,29 Lei/luna",
    /// "Economisesti 1.190 Lei", "12,50 lei/kg".
    private static let notPriceContext = ["rate de la", "rata", "/luna", "pe luna", "lei/luna", "per month", "/month", "/mo",
                                          "economisesti", "economisiti", "economie", "you save", "vs nou", "reducere", "discount",
                                          "/kg", "/buc", "/100", "per kg", "transport", "livrare", "delivery", "shipping"]
    /// "4.269 99 Lei" (decimals in a <sup>) → "4.269,99 Lei".
    private static let splitDecimals = try! NSRegularExpression(pattern: #"(?i)(\d)\s+(\d{2})\s*(lei|ron)(?![\p{L}])"#)

    static func isPriceContext(_ text: String) -> Bool {
        let f = text.lowercased()
        return !notPriceContext.contains { f.contains($0) }
    }

    static func parsePrice(_ raw: String, defaultCurrency: String?) -> ParsedPrice? {
        let text = splitDecimals.stringByReplacingMatches(in: raw, range: NSRange(location: 0, length: (raw as NSString).length),
                                                          withTemplate: "$1,$2 $3")
        let ns = text as NSString
        guard let m = priceRegex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let num = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ns.substring(with: m.range(at: 4))
        let cur = (m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ns.substring(with: m.range(at: 3))).lowercased()
        guard let v = ParseUtil.price(num.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "")), v > 0, v < 1_000_000 else { return nil }
        let code: String?
        switch cur {
        case "lei", "ron": code = "RON"
        case "€", "eur": code = "EUR"
        case "$", "usd": code = "USD"
        case "£", "gbp": code = "GBP"
        default: code = defaultCurrency
        }
        return ParsedPrice(value: v, currency: code)
    }

    static func grid(_ doc: Document, pageURL: URL, store: String, defaultCurrency: String?) -> [Product] {
        // Decimals in a superscript ("4.269<sup>99</sup> Lei") would otherwise read as 426,999.
        for sup in (try? doc.select("sup").array()) ?? [] {
            let t = ((try? sup.text()) ?? "").trimmingCharacters(in: .whitespaces)
            if t.count == 2, t.allSatisfy(\.isNumber) { _ = try? sup.text("," + t) }
        }
        // Price holders: the smallest elements whose own text is a price, plus elements that carry the price in an
        // attribute (Magento's data-price-amount, schema.org itemprop=price): "<span>69</span><span>75 Lei</span>".
        let candidates = (try? doc.select("body span, body div, body p, body strong, body b, body ins, body bdi, body em, body small, body td")) ?? Elements()
        let marked = (try? doc.select("body [data-price-amount], body [itemprop=price]").array()) ?? []
        var cards: [Element] = []
        var seen = Set<ObjectIdentifier>()
        for el in candidates.array() + marked {
            let own = el.ownText()
            let context = own + " " + ((try? el.parent()?.ownText()) ?? "")
            let attributePrice = ((try? el.attr("data-price-amount")) ?? "").isEmpty == false
                || (try? el.attr("itemprop")) == "price"
            guard attributePrice || (own.count < 40 && own.rangeOfCharacter(from: .decimalDigits) != nil && isPriceContext(context)
                  && (parsePrice(context, defaultCurrency: nil) != nil
                    || (own.count < 16 && ((try? el.className().lowercased().contains("price")) ?? false) && ParseUtil.price(own) != nil)))
            else { continue }
            if (try? el.attr("data-price-type"))?.lowercased().contains("old") == true { continue }
            if isOldPrice(el) { continue }
            // Walk up to the product card: the first ancestor holding a link and an image.
            var node: Element? = el.parent()
            var depth = 0
            while let n = node, depth < 8 {
                let hasImg = ((try? n.select("img").array()) ?? []).contains(where: isProductImage)
                let links = Set(((try? n.select("a[href]").array()) ?? []).compactMap { try? $0.attr("href") }.filter { !$0.hasPrefix("#") && !$0.hasPrefix("javascript") && !$0.contains("add-to-cart") })
                if hasImg && !links.isEmpty {
                    // Too big = a whole grid, not a card.
                    if links.count <= 4 && ((try? n.select("img").count) ?? 0) <= 6 {
                        let id = ObjectIdentifier(n)
                        if !seen.contains(id) { seen.insert(id); cards.append(n) }
                    }
                    break
                }
                node = n.parent(); depth += 1
            }
        }
        // A real listing repeats; a single match is usually a stray banner.
        guard cards.count >= 2 else { return [] }
        var out: [Product] = []
        for card in cards {
            guard let p = gridProduct(card, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency) else { continue }
            out.append(p)
        }
        return out
    }

    /// A crossed-out / "was" price (the element or one of its 2 closest parents).
    private static func isOldPrice(_ el: Element) -> Bool {
        var n: Element? = el
        var i = 0
        while let e = n, i < 3 {
            if oldPriceTags.contains(e.tagName().lowercased()) { return true }
            let cls = ((try? e.className()) ?? "")
            if !cls.isEmpty, isOldPriceClass(cls) { return true }
            n = e.parent(); i += 1
        }
        return false
    }

    /// `data-price-amount="69,75"` (Magento) or `<meta itemprop="price" content="69.75">`, skipping old prices.
    static func attributePrice(_ card: Element, defaultCurrency: String?) -> ParsedPrice? {
        for e in (try? card.select("[data-price-amount], [itemprop=price]").array()) ?? [] {
            if isOldPrice(e) || (try? e.attr("data-price-type"))?.lowercased().contains("old") == true { continue }
            let raw = ((try? e.attr("data-price-amount")) ?? "").isEmpty ? ((try? e.attr("content")) ?? "") : ((try? e.attr("data-price-amount")) ?? "")
            guard let v = ParseUtil.price(raw), v > 0, v < 1_000_000 else { continue }
            let cur = (try? card.select("[itemprop=priceCurrency]").first()?.attr("content"))?.uppercased()
            return ParsedPrice(value: v, currency: (cur?.isEmpty == false ? cur : nil) ?? defaultCurrency)
        }
        return nil
    }

    /// Not a delivery icon, logo or badge: "icon-shipping-car.svg", 24×24 images.
    static func isProductImage(_ img: Element) -> Bool {
        let src = (((try? img.attr("data-src")) ?? "").isEmpty ? ((try? img.attr("src")) ?? "") : ((try? img.attr("data-src")) ?? "")).lowercased()
        let cls = ((try? img.className()) ?? "").lowercased()
        if src.hasSuffix(".svg") || src.contains(".svg?") { return false }
        if ["icon", "logo", "badge", "flag", "rating", "star"].contains(where: { cls.contains($0) || src.split(separator: "/").last?.contains($0) == true }) {
            return false
        }
        for a in ["width", "height"] {
            if let v = Int((try? img.attr(a)) ?? ""), v > 0, v < 48 { return false }
        }
        return true
    }

    static func isOldPriceClass(_ cls: String) -> Bool {
        let lower = cls.lowercased()
        if oldPriceClassPhrases.contains(where: { lower.contains($0) }) { return true }
        // "price--old", "old_price", "oldPrice" → old, price
        let spaced = cls.replacingOccurrences(of: #"([a-z])([A-Z])"#, with: "$1 $2", options: .regularExpression).lowercased()
        let parts = spaced.split(whereSeparator: { !$0.isLetter })
        if parts.contains(where: { p in oldPriceClassWords.contains { p == $0 || (p.hasPrefix($0) && p.hasSuffix("price")) } }) { return true }
        // A discount badge ("product-icons discount": "841 lei Reducere"), not a "discount-price".
        let badge: Set<Substring> = ["discount", "saving", "savings", "economie", "reducere"]
        return parts.contains(where: badge.contains) && !parts.contains("price") && !parts.contains("pret")
    }

    static func gridProduct(_ card: Element, pageURL: URL, store: String, defaultCurrency: String?) -> Product? {
        let base = pageURL.absoluteString
        let links = ((try? card.select("a[href]").array()) ?? []).filter {
            let h = (try? $0.attr("href")) ?? ""
            return !h.hasPrefix("#") && !h.hasPrefix("javascript") && !h.contains("add-to-cart") && !h.contains("wishlist") && !h.contains("compare")
        }
        guard !links.isEmpty else { return nil }
        func isTitle(_ s: String) -> Bool {
            let f = TextMatch.fold(s)
            return s.count >= 6 && s.split(separator: " ").count >= 2 && parsePrice(s, defaultCurrency: nil) == nil
                && !notTitles.contains(where: { f == $0 || f.hasPrefix($0) })
        }
        var title = ""
        var href = ""
        if let h = try? card.select("h1 a, h2 a, h3 a, h4 a, [class*=title] a, [class*=name] a, a[class*=title], a[class*=name]").first(),
           let t = try? h.text(), isTitle(t) {
            title = t; href = (try? h.attr("href")) ?? ""
        }
        if title.isEmpty, let h = try? card.select("h1, h2, h3, h4, [class*=title], [class*=name]").first(), let t = try? h.text(), isTitle(t) {
            title = t
        }
        if title.isEmpty {
            for a in links {
                let t = ((try? a.text()) ?? "").isEmpty ? ((try? a.attr("title")) ?? "") : ((try? a.text()) ?? "")
                if isTitle(t) && t.count > title.count { title = t; href = (try? a.attr("href")) ?? "" }
            }
        }
        if title.isEmpty, let alt = try? card.select("img[alt]").first()?.attr("alt"), isTitle(alt) { title = alt }
        if href.isEmpty {
            // The link that most of the card points to (image + title share it).
            var counts: [String: Int] = [:]
            for a in links { counts[(try? a.attr("href")) ?? "", default: 0] += 1 }
            href = counts.max { $0.value < $1.value }?.key ?? ""
        }
        title = ParseUtil.clean(title)
        guard !title.isEmpty, let url = ParseUtil.absoluteURL(href, base: base), url.path.count > 1 else { return nil }

        // Current price: skip crossed-out old prices (and any block that still contains one), prefer sale prices.
        var price: ParsedPrice?
        var fallback: ParsedPrice?
        for e in (try? card.select("*").array()) ?? [] {
            let t = (try? e.text()) ?? ""
            guard t.count < 60, !isOldPrice(e), isPriceContext(t), let p = parsePrice(t, defaultCurrency: defaultCurrency) else { continue }
            // "Rate de la <span>240,29 lei</span>/luna": the words around the number decide.
            if let parentOwn = e.parent()?.ownText(), !isPriceContext(parentOwn) { continue }
            let containsOld = ((try? e.select("del, s, strike").isEmpty()) == false)
                || (((try? e.select("[class]").array()) ?? []).contains { $0 !== e && isOldPrice($0) })
            if containsOld { continue }
            let cls = ((try? e.className()) ?? "").lowercased() + " " + ((try? e.parent()?.className()) ?? "").lowercased()
            let preferred = e.tagName() == "ins" || e.parent()?.tagName() == "ins"
                || ["sale", "special", "current", "final", "promo", "new"].contains { cls.contains($0) }
            if preferred { price = p; break }
            if fallback == nil { fallback = p }
        }
        price = price ?? fallback
        if let p = attributePrice(card, defaultCurrency: defaultCurrency), price == nil || abs(price!.value - p.value) > 0.01 {
            // The machine-readable price beats text that was split over several elements.
            price = p
        }
        let imgEl = ((try? card.select("img").array()) ?? []).first(where: isProductImage)
        var img = ""
        for a in ["data-src", "data-lazy-src", "data-original", "src", "data-srcset", "srcset"] {
            let v = ((try? imgEl?.attr(a)) ?? "").split(separator: " ").first.map(String.init) ?? ""
            if !v.isEmpty, !v.hasPrefix("data:"), !v.lowercased().hasSuffix(".svg"), !v.contains("placeholder") { img = v; break }
        }
        let text = TextMatch.fold((try? card.text()) ?? "")
        let outOfStock = ["stoc epuizat", "indisponibil", "out of stock", "sold out", "nu este in stoc", "nu mai este disponibil", "ausverkauft"].contains { text.contains($0) }
        return Product(
            title: title, url: url, imageURL: ParseUtil.absoluteURL(img, base: base),
            price: price?.value, currency: price?.currency, rating: nil, reviewCount: nil,
            store: store, isSponsored: ParseUtil.looksSponsored(card), inStock: !outOfStock)
    }
}

// MARK: - One product page ("Find it cheaper", price checks)

extension GenericShopParser {
    /// The product a product page is about, at the price shown there: JSON-LD first, then microdata,
    /// then the page's heading and meta tags. Nil when the page doesn't look like one product.
    public static func pageProduct(_ html: String, pageURL: URL) -> Product? {
        guard let doc = try? SwiftSoup.parse(html, pageURL.absoluteString) else { return nil }
        let store = storeName(pageURL)
        let defaultCurrency = (pageURL.host ?? "").hasSuffix(".ro") ? "RON" : nil

        var nodes: [[String: Any]] = []
        for s in (try? doc.select("script[type=application/ld+json]")) ?? Elements() {
            let raw = s.data().trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"[\u0000-\u001F]"#, with: " ", options: .regularExpression)
            guard let d = raw.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) else { continue }
            collect(obj, into: &nodes)
        }
        // The page's own product has this page's URL (or none); related products link elsewhere.
        func points(_ n: [String: Any]) -> Int {
            var s = 0
            if let u = string(n["url"]).flatMap({ ParseUtil.absoluteURL($0, base: pageURL.absoluteString) }) {
                s += samePage(u, pageURL) ? 3 : -2
            } else { s += 1 }
            if n["offers"] != nil { s += 1 }
            if string(n["name"]) != nil { s += 1 }
            return s
        }
        let candidates = nodes.enumerated()
            .filter { isType($0.element["@type"], "Product") || isType($0.element["@type"], "ProductGroup") }
            .sorted { (points($0.element), -$0.offset) > (points($1.element), -$1.offset) }
        var found: Product?
        if let best = candidates.first, points(best.element) > 0,
           let p = product(from: best.element, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency), p.title.count >= 4 {
            found = p
        } else if let p = microdata(doc, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency).first(where: { samePage($0.url, pageURL) })
                    ?? microdata(doc, pageURL: pageURL, store: store, defaultCurrency: defaultCurrency).first {
            found = p
        }

        // Fill what is missing from the page itself (Amazon has no structured data at all).
        let heading = [
            text(doc, "#productTitle"), text(doc, "h1"),
            meta(doc, "og:title").map(stripSiteSuffix),
        ].compactMap { $0 }.first { $0.count >= 4 }
        var p = found ?? {
            guard let heading else { return nil }
            return Product(title: heading, url: pageURL, imageURL: nil, price: nil, currency: nil,
                           rating: nil, reviewCount: nil, store: store)
        }()
        guard p != nil else { return nil }
        p!.url = pageURL
        // The page the user chose is not an ad, whatever promo badge it carries.
        p!.isSponsored = false
        p!.isStorePromoted = false
        p!.title = ParseUtil.clean(p!.title)
        if p!.imageURL == nil, let img = meta(doc, "og:image") ?? attr(doc, "#landingImage", "src") {
            p!.imageURL = ParseUtil.absoluteURL(img, base: pageURL.absoluteString)
        }
        if p!.price == nil, let pr = metaPrice(doc, defaultCurrency: defaultCurrency, host: pageURL.host ?? "") {
            p!.price = pr.value
            p!.currency = pr.currency
        }
        // Only a heading, and no price: a category or search page ("Telefoane Mobile"), not one product.
        if found == nil && p!.price == nil && meta(doc, "og:type")?.lowercased().contains("product") != true { return nil }
        return p
    }

    static func samePage(_ a: URL, _ b: URL) -> Bool {
        baseHost(a) == baseHost(b) && a.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) == b.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private static func text(_ doc: Document, _ css: String) -> String? {
        guard let t = try? doc.select(css).first()?.text() else { return nil }
        let c = ParseUtil.clean(t)
        return c.isEmpty ? nil : c
    }

    private static func attr(_ doc: Document, _ css: String, _ name: String) -> String? {
        guard let v = try? doc.select(css).first()?.attr(name), !v.isEmpty else { return nil }
        return v
    }

    private static func meta(_ doc: Document, _ property: String) -> String? {
        attr(doc, "meta[property=\(property)]", "content") ?? attr(doc, "meta[name=\(property)]", "content")
    }

    /// "Apa de Parfum … - eMAG.ro" → "Apa de Parfum …"
    static func stripSiteSuffix(_ s: String) -> String {
        for sep in [" - ", " | ", " – ", " — "] {
            if let r = s.range(of: sep, options: .backwards), s.distance(from: r.upperBound, to: s.endIndex) <= 30 {
                return String(s[..<r.lowerBound])
            }
        }
        return s
    }

    private static func metaPrice(_ doc: Document, defaultCurrency: String?, host: String) -> ParsedPrice? {
        if let amount = meta(doc, "product:price:amount") ?? meta(doc, "og:price:amount"), let v = ParseUtil.price(amount), v > 0 {
            let cur = (meta(doc, "product:price:currency") ?? meta(doc, "og:price:currency"))?.uppercased()
            return ParsedPrice(value: v, currency: cur ?? defaultCurrency)
        }
        if let el = try? doc.select("[itemprop=price]").first() {
            let raw = (try? el.attr("content")).flatMap { $0.isEmpty ? nil : $0 } ?? ((try? el.text()) ?? "")
            if let v = ParseUtil.price(raw), v > 0 {
                let cur = (try? doc.select("[itemprop=priceCurrency]").first()?.attr("content")).flatMap { $0.isEmpty ? nil : $0.uppercased() }
                return ParsedPrice(value: v, currency: cur ?? defaultCurrency)
            }
        }
        // Amazon: the buy-box price.
        for css in ["#corePrice_feature_div .a-offscreen", "#corePriceDisplay_desktop_feature_div .a-offscreen", ".a-price .a-offscreen"] {
            if let t = text(doc, css), let v = ParseUtil.price(t), v > 0 {
                return ParsedPrice(value: v, currency: AmazonProvider.currencyCode(t, host: host))
            }
        }
        return nil
    }
}
