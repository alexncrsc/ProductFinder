import Foundation

/// "Find it cheaper": read the product on a shop's page the user pasted, then search the same product everywhere.
public enum LinkLookup {
    public struct Found: Sendable {
        /// What the link sells, at the link's price.
        public let product: Product
        /// What to search to find it in other shops.
        public let query: String
    }

    public enum LookupError: Error, LocalizedError, Sendable {
        case notAProductPage
        public var errorDescription: String? {
            "That page doesn't show a single product. Paste the link of a product page."
        }
    }

    /// What went wrong reading a link, in words for the user.
    public static func message(for error: Error, url: URL) -> String {
        let shop = storeName(url)
        switch error {
        case FetchError.http(404), FetchError.http(410):
            return "That page doesn't exist on \(shop) any more. Check the link."
        case FetchError.http(let code):
            return "\(shop) answered with an error (\(code)). Try again in a moment."
        case FetchError.blocked:
            return "\(shop) doesn't let apps read its pages right now. Search for the product by name instead."
        case FetchError.timeout:
            return "\(shop) took too long to answer. Try again in a moment."
        case FetchError.network:
            return "Couldn't reach \(url.host ?? shop). Check the link and your internet connection."
        default:
            return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// A link the user pasted or typed ("https://www.emag.ro/…/pd/…", "emag.ro/…"); nil for search words.
    public static func productURL(in text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(" ") else { return nil }
        if !t.lowercased().hasPrefix("http") {
            // "emag.ro/…" or "www.emag.ro/…": a host with a dot, then a path.
            guard t.range(of: #"^[a-z0-9.-]+\.[a-z]{2,}/\S+"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
            t = "https://" + t
        }
        guard let u = URL(string: t), let scheme = u.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = u.host, host.contains("."), u.path.count > 1 else { return nil }
        return u
    }

    /// The shop's name as the search sources call it, so its offer isn't counted twice.
    public static func storeName(_ url: URL) -> String {
        let s = GenericShopParser.storeName(url)
        let known = ["emag.ro": "eMAG", "cel.ro": "CEL.ro", "auchan.ro": "Auchan", "amazon.de": "Amazon.de", "amazon.com": "Amazon.com"]
        if let k = known[s] { return k }
        if let site = SiteSearchProvider.sites.first(where: { URL(string: $0.searchURL.replacingOccurrences(of: "{q}", with: "x")).map(GenericShopParser.storeName) == s }) { return site.name }
        return s
    }

    public static func find(_ url: URL, client: HTTPClient = .shared) async throws -> Found {
        let html = try await client.html(url, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8",
                                         blockMarkers: (url.host ?? "").contains("amazon.") ? AmazonProvider.blockMarkers : [])
        if ParseUtil.isCaptchaGate(html) { throw FetchError.blocked("the shop asks for a captcha") }
        guard var p = GenericShopParser.pageProduct(html, pageURL: url) else { throw LookupError.notAProductPage }
        p.store = storeName(url)
        return Found(product: p, query: query(for: p.title))
    }

    /// Same address once tracking parameters are ignored.
    public static func sameLink(_ a: URL, _ b: URL) -> Bool { GenericShopParser.samePage(a, b) }

    /// The words that find this product in other shops:
    ///  - brand + model code when there is one: "Sony WH-1000XM5" (colour letter dropped), "Samsung Galaxy S24 Ultra";
    ///  - otherwise the title's opening words, through the brand: "Cafea boabe Lavazza Crema e Aroma 1 kg".
    public static func query(for title: String) -> String {
        let doc = TextMatch.Doc(title)
        let brand = TextMatch.brand(doc)
        let words = title
            .replacingOccurrences(of: #"\s+[-–—|]\s+|[,;()\[\]/]"#, with: " , ", options: .regularExpression)
            .split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"'®™©:!.")) }
            .filter { !$0.isEmpty }
        func folded(_ w: String) -> String { TextMatch.fold(w).replacingOccurrences(of: " ", with: "") }
        func isColor(_ w: String) -> Bool { TextMatch.colorWords.contains(folded(w)) }

        // 1. Brand + model code.
        if let brand, let i = words.firstIndex(where: { isModelCode($0) }) {
            var code = words[i]
            let n = folded(code).replacingOccurrences(of: "-", with: "")
            if TextMatch.normalizedCode(n) != n { code.removeLast() }
            var parts: [String] = []
            let brandWord = words.first { folded($0) == brand } ?? brand.capitalized
            parts.append(brandWord)
            // The series name just before the code ("Galaxy", "Vivobook", "Tune"), not the brand or a product word.
            if i > 0 {
                let prev = words[i - 1], f = folded(prev)
                if f != brand, prev != ",", prev.rangeOfCharacter(from: .letters) != nil, !Lexicon.stopwords.contains(f),
                   !Lexicon.entries.contains(where: { $0.isProductType && $0.allForms.contains(f) }) {
                    parts.append(prev)
                }
            }
            parts.append(code)
            // A variant word right after the code belongs to the model ("S24 Ultra", "15 Pro").
            if i + 1 < words.count, Lexicon.variantWords.contains(folded(words[i + 1])) { parts.append(words[i + 1]) }
            return parts.joined(separator: " ")
        }

        // 2. Opening words: whole chunks until there are 3 words and the brand (5 when the brand is not one
        //    the app knows, so it is likely among them), at most 7 words; no colours.
        var out: [String] = []
        var hasBrand = brand == nil
        let enough = brand == nil ? 5 : 3
        for w in words {
            if w == "," {
                if out.count >= enough && hasBrand { break }
                continue
            }
            if isColor(w) { continue }
            out.append(w)
            if let brand, folded(w) == brand { hasBrand = true }
            if out.count >= 7 { break }
        }
        // The package size matters for groceries ("1 kg", "500 ml"); storage sizes do not identify a product.
        // ("5G" in a phone title is the network, not 5 grams: grams need at least two digits.)
        let sizeRx = #"\b(?:\d{2,}(?:[.,]\d+)?\s?g|\d+(?:[.,]\d+)?\s?(?:kg|ml|l))\b"#
        let joined = out.joined(separator: " ")
        if joined.range(of: sizeRx, options: [.regularExpression, .caseInsensitive]) == nil,
           let r = title.range(of: sizeRx, options: [.regularExpression, .caseInsensitive]) {
            // The word limit may have cut "1 kg" to "1": don't say the number twice.
            if let last = out.last, last.allSatisfy(\.isNumber), title[r].hasPrefix(last) { out.removeLast() }
            out.append(String(title[r]))
        }
        return out.joined(separator: " ")
    }

    static func isModelCode(_ w: String) -> Bool {
        let n = TextMatch.fold(w).replacingOccurrences(of: "-", with: "").replacingOccurrences(of: " ", with: "")
        return !TextMatch.modelCodes(TextMatch.Doc(n)).isEmpty
    }

    /// The search result, with the product the link sells first (its offers include the link).
    public static func focus(_ r: SearchResult, on url: URL) -> SearchResult {
        func holds(_ x: RankedProduct) -> Bool {
            sameLink(x.product.url, url) || x.offers.contains { sameLink($0.url, url) }
        }
        var r = r
        if let i = r.products.firstIndex(where: holds), i > 0 { r.products.insert(r.products.remove(at: i), at: 0) }
        if let i = r.allMatches.firstIndex(where: holds), i > 0 { r.allMatches.insert(r.allMatches.remove(at: i), at: 0) }
        return r
    }
}
