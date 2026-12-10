import Foundation
import SwiftSoup

/// eMAG.ro — largest Romanian store. Server-rendered search with ratings and review counts.
public struct EmagProvider: ProductProvider {
    public let name = "eMAG"
    public let region = "RO"
    let client: HTTPClient

    public init(client: HTTPClient = .shared) { self.client = client }

    public func search(_ query: SearchQuery) async throws -> [Product] {
        let q = query.storeQueryRO.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? ""
        guard let url = URL(string: "https://www.emag.ro/search/\(q)") else { return [] }
        let html = try await client.html(url, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8")
        let products = try Self.parse(html)
        if ParseUtil.isCaptchaGate(html) { throw FetchError.blocked("captcha") }
        if products.isEmpty && ParseUtil.looksLikeChallenge(html) { throw FetchError.blocked("challenge page") }
        return products
    }

    public static func parse(_ html: String) throws -> [Product] {
        let doc = try SwiftSoup.parse(html, "https://www.emag.ro/")
        var out: [Product] = []
        for card in try doc.select("div.card-item[data-url], div.card-item.js-product-data") {
            let title = ParseUtil.clean(
                (try? card.attr("data-name")).flatMap { $0.isEmpty ? nil : $0 }
                ?? (try? card.select(".card-v2-title, h2 a").first()?.text()) ?? "")
            let href = (try? card.attr("data-url")).flatMap { $0.isEmpty ? nil : $0 }
                ?? (try? card.select("a.js-product-url").first()?.attr("href")) ?? ""
            guard !title.isEmpty, let url = ParseUtil.absoluteURL(href, base: "https://www.emag.ro/") else { continue }

            // Price: visible price first, data attribute as fallback.
            var price: Double?
            if let p = try? card.select("p.product-new-price").first() {
                let txt = (try? p.text()) ?? ""
                price = ParseUtil.price(txt.replacingOccurrences(of: "Lei", with: "").replacingOccurrences(of: "lei", with: ""))
            }
            if price == nil || price == 0 { price = Double((try? card.attr("data-offer-vcr-price")) ?? "") }

            var img = (try? card.select(".card-v2-thumb img, img").first()?.attr("src")) ?? ""
            if img.isEmpty || img.hasPrefix("data:") {
                img = (try? card.select("img").first()?.attr("data-src")) ?? ""
            }
            if img.isEmpty { img = (try? card.select("[data-img]").first()?.attr("data-img")) ?? "" }

            let ratingText = (try? card.select(".average-rating").first()?.text()) ?? ""
            var rating = ParseUtil.firstNumber(ratingText)
            if rating == nil, let cls = try? card.select(".star-rating").first()?.className(),
               let r = cls.range(of: #"rated-(\d+(?:\.\d+)?)"#, options: .regularExpression) {
                rating = Double(cls[r].replacingOccurrences(of: "rated-", with: ""))
            }
            var reviews: Int?
            if let t = try? card.select(".star-rating-text .visible-xs-inline-block").first()?.text() { reviews = ParseUtil.count(t) }
            if reviews == nil, let t = try? card.select(".star-rating-text").first()?.text(),
               let r = t.range(of: #"(\d[\d.]*)\s*review"#, options: .regularExpression) {
                reviews = ParseUtil.count(String(t[r]))
            }
            if rating == nil { reviews = nil }

            let availability = ((try? card.select("[class*=text-availability]").first()?.className()) ?? "").lowercased()
            let availText = ((try? card.select(".card-estimate-placeholder").first()?.text()) ?? "").lowercased()
            let inStock = !(availability.contains("out_of_stock") || availability.contains("unavailable")
                            || availText.contains("indisponibil") || availText.contains("stoc epuizat") || availText.contains("nu mai este"))

            let category = (try? card.attr("data-category-trail")).flatMap { $0.isEmpty ? nil : $0 }

            out.append(Product(
                title: title, url: url,
                imageURL: ParseUtil.absoluteURL(img, base: "https://www.emag.ro/"),
                price: price, currency: "RON", rating: rating, reviewCount: reviews,
                store: "eMAG", category: category,
                isSponsored: ParseUtil.looksSponsored(card), inStock: inStock))
        }
        return dedupeByURL(out)
    }
}

func dedupeByURL(_ list: [Product]) -> [Product] {
    var seen = Set<String>()
    return list.filter { seen.insert($0.url.absoluteString).inserted }
}
