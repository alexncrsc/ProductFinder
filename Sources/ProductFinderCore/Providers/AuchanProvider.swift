import Foundation

/// Auchan.ro: hypermarket with electronics, home, food. Uses the store's public catalog API (VTEX), which returns
/// plain JSON: far more reliable than parsing pages. No ratings in this API.
public struct AuchanProvider: ProductProvider {
    public let name = "Auchan"
    public let region = "RO"
    let client: HTTPClient

    public init(client: HTTPClient = .shared) { self.client = client }

    public func search(_ query: SearchQuery) async throws -> [Product] {
        let text = TextMatch.tokens(TextMatch.fold(query.storeQueryRO)).joined(separator: " ")
        guard !text.isEmpty,
              let q = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let url = URL(string: "https://www.auchan.ro/api/catalog_system/pub/products/search/?ft=\(q)&_from=0&_to=39")
        else { return [] }
        let json = try await client.json(url)
        return Self.parse(json)
    }

    static func parse(_ json: Any) -> [Product] {
        guard let items = json as? [[String: Any]] else { return [] }
        var out: [Product] = []
        for p in items {
            guard let title = (p["productName"] as? String).map(ParseUtil.clean), !title.isEmpty,
                  let link = p["link"] as? String, let url = ParseUtil.absoluteURL(link, base: "https://www.auchan.ro/"),
                  let sku = (p["items"] as? [[String: Any]])?.first
            else { continue }
            let image = ((sku["images"] as? [[String: Any]])?.first?["imageUrl"] as? String).flatMap { ParseUtil.absoluteURL($0, base: "https://www.auchan.ro/") }
            let offer = ((sku["sellers"] as? [[String: Any]])?.first?["commertialOffer"] as? [String: Any]) ?? [:]
            let price = (offer["Price"] as? NSNumber)?.doubleValue
            let qty = (offer["AvailableQuantity"] as? NSNumber)?.intValue ?? 0
            let available = (offer["IsAvailable"] as? Bool) ?? (qty > 0)
            let category = (p["categories"] as? [String])?.first?.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            out.append(Product(
                title: title, url: url, imageURL: image,
                price: (price ?? 0) > 0 ? price : nil, currency: "RON",
                rating: nil, reviewCount: nil, store: "Auchan", category: category,
                inStock: available && (price ?? 0) > 0))
        }
        return dedupeByURL(out)
    }
}
