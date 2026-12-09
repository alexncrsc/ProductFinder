import Foundation
import SwiftSoup

/// Amazon (international). Tries amazon.de first (ships to Romania), then amazon.com.
public struct AmazonProvider: ProductProvider {
    public let name = "Amazon"
    public let region = "INTL"
    let client: HTTPClient
    let domains: [String]

    public init(client: HTTPClient = .shared, domains: [String] = ["www.amazon.de", "www.amazon.com"]) {
        self.client = client
        self.domains = domains
    }

    static let blockMarkers = ["robot check", "validatecaptcha", "api-services-support@amazon.com", "/errors/validatecaptcha"]

    public func search(_ query: SearchQuery) async throws -> [Product] {
        var lastError: Error = FetchError.network("no domain")
        for domain in domains {
            try Task.checkCancellation()
            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = domain
            comps.path = "/s"
            comps.queryItems = [URLQueryItem(name: "k", value: query.storeQueryEN)]
            if domain.hasSuffix(".de") { comps.queryItems?.append(URLQueryItem(name: "language", value: "en_GB")) }
            guard let url = comps.url else { continue }
            do {
                let html = try await client.html(url, acceptLanguage: "en-US,en;q=0.9", blockMarkers: Self.blockMarkers)
                let products = try Self.parse(html, host: domain)
                if !products.isEmpty { return products }
                if ParseUtil.looksLikeChallenge(html) { lastError = FetchError.blocked("challenge page"); continue }
                return []
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    public static func parse(_ html: String, host: String) throws -> [Product] {
        let base = "https://\(host)/"
        let doc = try SwiftSoup.parse(html, base)
        var out: [Product] = []
        for card in try doc.select("div[data-component-type=s-search-result]") {
            let asin = (try? card.attr("data-asin")) ?? ""
            guard asin.count == 10 else { continue }

            // Normal layout: one <h2> with the full title. Brand layout: a short <h2> with just the
            // brand ("Sony") plus another heading with the rest. Take the longest; fall back to image alt.
            var candidates: [String] = []
            let adPrefix = #"^(Sponsored Ad|Gesponserte Anzeige|Sponsored)\s*[–-]\s*"#
            for h in try card.select("h2, [data-cy=title-recipe] a span") {
                for raw in [(try? h.attr("aria-label")) ?? "", (try? h.text()) ?? ""] {
                    let c = ParseUtil.clean(raw).replacingOccurrences(of: adPrefix, with: "", options: .regularExpression)
                    if !c.isEmpty { candidates.append(c) }
                }
            }
            let brand = candidates.filter { !$0.isEmpty }.min(by: { $0.count < $1.count }) ?? ""
            var title = candidates.max(by: { $0.count < $1.count }) ?? ""
            if title.split(separator: " ").count <= 2 {
                let alt = ParseUtil.clean((try? card.select("img.s-image").first()?.attr("alt")) ?? "")
                    .replacingOccurrences(of: #"\.\.\.$|…$"#, with: "", options: .regularExpression)
                if alt.count > title.count { title = alt }
            }
            if !brand.isEmpty, brand.split(separator: " ").count <= 2, brand != title,
               !title.lowercased().contains(brand.lowercased()) {
                title = brand + " " + title
            }
            guard !title.isEmpty, let url = URL(string: "https://\(host)/dp/\(asin)") else { continue }

            // Price + currency from the main (non-strikethrough) price.
            var price: Double?
            var currency: String?
            if let off = try card.select("span.a-price:not(.a-text-price) span.a-offscreen").first() {
                let t = (try? off.text()) ?? ""
                price = ParseUtil.price(t)
                currency = currencyCode(t, host: host)
            }

            let ratingTxt = (try? card.select("span.a-icon-alt").first()?.text()) ?? ""
            var rating = ParseUtil.firstNumber(ratingTxt)
            if let r = rating, r > 5 { rating = nil }
            var reviews: Int?
            if let a = try card.select("[aria-label$=ratings], [aria-label$=rating], [aria-label$=Bewertungen]").first() {
                reviews = ParseUtil.count((try? a.attr("aria-label")) ?? "")
            }
            if reviews == nil, let t = try? card.select("span.s-underline-text").first()?.text() {
                reviews = ParseUtil.count(t)
            }

            var img = (try? card.select("img.s-image").first()?.attr("src")) ?? ""
            // Ask for a bigger rendition for the card view.
            img = img.replacingOccurrences(of: #"\._[A-Z]{2}_[A-Z0-9_,]+_\."#, with: "._AC_UL640_.", options: .regularExpression)

            let cls = ((try? card.className()) ?? "")
            let sponsored = cls.contains("AdHolder") || ParseUtil.looksSponsored(card)
                || ((try? card.select("a[href*=/sspa/], a[href*=sp_csd]").isEmpty()) == false)

            out.append(Product(
                title: title, url: url,
                imageURL: ParseUtil.absoluteURL(img, base: base),
                price: price, currency: currency, rating: rating, reviewCount: reviews,
                store: host.hasSuffix(".de") ? "Amazon.de" : "Amazon.com", category: nil,
                isSponsored: sponsored, inStock: price != nil))
        }
        return dedupeByURL(out)
    }

    static func currencyCode(_ text: String, host: String) -> String {
        let t = text.uppercased()
        if t.contains("RON") || t.contains("LEI") { return "RON" }
        if t.contains("€") || t.contains("EUR") { return "EUR" }
        if t.contains("£") || t.contains("GBP") { return "GBP" }
        if t.contains("$") || t.contains("USD") { return "USD" }
        return host.hasSuffix(".com") ? "USD" : "EUR"
    }
}
