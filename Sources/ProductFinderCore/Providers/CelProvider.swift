import Foundation
import SwiftSoup

/// CEL.ro — Romanian electronics & home store. No ratings in listings.
public struct CelProvider: ProductProvider {
    public let name = "CEL.ro"
    public let region = "RO"
    let client: HTTPClient

    public init(client: HTTPClient = .shared) { self.client = client }

    public func search(_ query: SearchQuery) async throws -> [Product] {
        let words = TextMatch.tokens(TextMatch.fold(query.storeQueryRO))
            .map { $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? $0 }
        guard !words.isEmpty, let url = URL(string: "https://www.cel.ro/cauta/\(words.joined(separator: "+"))/") else { return [] }
        let html = try await client.html(url, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8")
        // Never get around a captcha: report the shop as limiting requests.
        if ParseUtil.isCaptchaGate(html) { throw FetchError.blocked("captcha") }
        let products = try Self.parse(html)
        if products.isEmpty && ParseUtil.looksLikeChallenge(html) { throw FetchError.blocked("challenge page") }
        return products
    }

    public static func parse(_ html: String) throws -> [Product] {
        let doc = try SwiftSoup.parse(html, "https://www.cel.ro/")
        var out: [Product] = []
        for card in try doc.select("div.product_data, div.productListing-tot") {
            let link = try card.select("h2.productTitle a, a.product_name, .productListing-nume a[href]").first()
            let title = ParseUtil.clean((try? link?.text()) ?? "")
            let href = (try? link?.attr("href")) ?? ""
            guard !title.isEmpty, let url = ParseUtil.absoluteURL(href, base: "https://www.cel.ro/") else { continue }

            var price: Double?
            if let p = try card.select("span.price, [data-productPrice]").first() {
                let content = (try? p.attr("content")) ?? ""
                price = ParseUtil.price(content.isEmpty ? ((try? p.text()) ?? "") : content)
            }
            let imgEl = try card.select(".productListing-poza img, img").first()
            var img = (try? imgEl?.attr("src")) ?? ""
            if img.isEmpty || img.hasPrefix("data:") { img = (try? imgEl?.attr("data-src")) ?? "" }

            let stock = ((try? card.select(".info_stoc, .stoc_list").first()?.text()) ?? "").lowercased()
            let inStock = !(stock.contains("indisponibil") || stock.contains("nu este in stoc") || stock.contains("epuizat") || stock.contains("stoc 0"))

            let stamps = ((try? card.select(".stampsWrapper").text()) ?? "").lowercased()
            let promoted = stamps.contains("recomandat")

            out.append(Product(
                title: title, url: url,
                imageURL: ParseUtil.absoluteURL(img, base: "https://www.cel.ro/"),
                price: price, currency: "RON", rating: nil, reviewCount: nil,
                store: "CEL.ro", category: nil,
                isSponsored: ParseUtil.looksSponsored(card), isStorePromoted: promoted, inStock: inStock))
        }
        return dedupeByURL(out)
    }
}
