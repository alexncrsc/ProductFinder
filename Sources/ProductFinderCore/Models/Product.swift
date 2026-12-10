import Foundation

/// A product offer scraped from one store.
public struct Product: Identifiable, Hashable, Sendable, Codable {
    public var id: String { store + "|" + url.absoluteString }

    public var title: String
    public var url: URL
    public var imageURL: URL?
    public var price: Double?
    public var currency: String?
    /// Average rating on a 0–5 scale.
    public var rating: Double?
    public var reviewCount: Int?
    public var store: String
    public var category: String?
    /// The store marked this item as an ad / sponsored / promoted placement.
    public var isSponsored: Bool
    /// The store pushes this item (e.g. "recommended" stamp) without calling it an ad.
    public var isStorePromoted: Bool
    public var inStock: Bool
    /// Barcode (EAN/UPC) and manufacturer part number, when the shop publishes them: the surest way to tell
    /// that two shops sell the very same product.
    public var gtin: String?
    public var mpn: String?

    public init(
        title: String, url: URL, imageURL: URL?, price: Double?, currency: String?,
        rating: Double?, reviewCount: Int?, store: String, category: String? = nil,
        isSponsored: Bool = false, isStorePromoted: Bool = false, inStock: Bool = true,
        gtin: String? = nil, mpn: String? = nil
    ) {
        self.title = title
        self.url = url
        self.imageURL = imageURL
        self.price = price
        self.currency = currency
        self.rating = rating
        self.reviewCount = reviewCount
        self.store = store
        self.category = category
        self.isSponsored = isSponsored
        self.isStorePromoted = isStorePromoted
        self.inStock = inStock
        self.gtin = gtin
        self.mpn = mpn
    }

    public var formattedPrice: String? { Self.format(price, currency) }

    /// "1.299,99 lei", "€49.90", "$20".
    public static func format(_ price: Double?, _ currency: String?) -> String? {
        guard let price else { return nil }
        let n = number(price, decimals: price.rounded() == price ? 0 : 2)
        switch currency?.uppercased() {
        case "RON", "LEI", nil: return "\(n) lei"
        case "EUR": return "€\(n)"
        case "USD": return "$\(n)"
        case "GBP": return "£\(n)"
        case let c?: return "\(n) \(c)"
        }
    }

    /// Price in lei, at today's BNR rate.
    public var priceRON: Double? { price.flatMap { Currency.toRON($0, currency) } }

    /// "≈ 2,240 lei" for prices in another currency; nil for prices already in lei.
    public var approxLeiLabel: String? { Self.approxLei(price, currency) }

    static func approxLei(_ price: Double?, _ currency: String?) -> String? {
        guard let c = currency?.uppercased(), c != "RON", c != "LEI", let ron = price.flatMap({ Currency.toRON($0, c) }) else { return nil }
        return "≈ " + lei(ron)
    }

    /// "1.149 lei" (no decimals from 100 lei up), "46,50 lei".
    public static func lei(_ ron: Double) -> String {
        let whole = ron >= 100 || ron.rounded() == ron
        return number(whole ? ron.rounded() : ron, decimals: whole ? 0 : 2) + " lei"
    }

    /// Romanian number style, whatever the Mac's language: "1.299,99". Same as the shops write it.
    static func number(_ v: Double, decimals: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "ro_RO")
        f.groupingSeparator = "."
        f.decimalSeparator = ","
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }
}

/// One shop's price for a product.
public struct Offer: Identifiable, Hashable, Sendable, Codable {
    public var id: String { url.absoluteString }
    public var store: String
    public var title: String
    public var url: URL
    public var price: Double?
    public var currency: String?
    public var inStock: Bool

    public init(_ p: Product) {
        store = p.store
        title = p.title
        url = p.url
        price = p.price
        currency = p.currency
        inStock = p.inStock
    }

    public var priceRON: Double? { price.flatMap { Currency.toRON($0, currency) } }
    public var formattedPrice: String? { Product.format(price, currency) }
    public var approxLeiLabel: String? { Product.approxLei(price, currency) }

    /// Cheapest first (in lei); offers without a price last.
    public static func cheaperFirst(_ a: Offer, _ b: Offer) -> Bool {
        switch (a.priceRON, b.priceRON) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        default: return false
        }
    }
}

/// A product after ranking, with the reasons it was picked.
public struct RankedProduct: Identifiable, Hashable, Sendable {
    public var id: String { product.id }
    public var product: Product
    public var score: Double
    public var relevance: Double
    public var quality: Double
    /// Query terms found in the product.
    public var matchedTerms: [String]
    /// Short human-readable reasons ("4.7★ (2,181)", "under budget").
    public var reasons: [String]
    /// Every shop selling this product (this listing included), cheapest first.
    public var offers: [Offer] = []

    /// Other stores that sell (nearly) the same product.
    public var alsoAt: [String] {
        var seen: Set<String> = [product.store]
        return offers.compactMap { o in seen.insert(o.store).inserted ? o.store : nil }
    }

    /// The cheapest of several offers, when it is cheaper than this listing.
    public var cheaper: Offer? {
        guard offers.count > 1, let best = offers.first, best.url != product.url,
              let b = best.priceRON, let own = product.priceRON, b < own - 0.005 else { return nil }
        return best
    }

    /// The lowest price in lei over all shops (for sorting by price).
    public var lowestPriceRON: Double? {
        offers.compactMap(\.priceRON).min() ?? product.priceRON
    }

    /// Number of different shops with an offer.
    public var shopCount: Int { Set(offers.map(\.store)).union([product.store]).count }
}

public enum SourceState: Sendable, Equatable {
    case ok(count: Int)
    case empty
    case blocked
    case failed(String)
    case disabled
    /// Not asked: a specialist shop that doesn't sell this kind of product.
    case skipped
    /// Still running (only seen in partial results).
    case loading

    /// Off or not asked: not shown in the status bar.
    public var isHidden: Bool { self == .disabled || self == .skipped }

    public var isSuccess: Bool {
        switch self {
        case .ok, .empty: return true
        default: return false
        }
    }
}

public struct SourceStatus: Identifiable, Sendable, Equatable {
    public var id: String { name }
    public var name: String
    public var state: SourceState
    public var millis: Int
}

public struct SearchResult: Sendable {
    public var query: SearchQuery
    /// The best matches (up to the chosen number, at most a few per shop).
    public var products: [RankedProduct]
    /// Every good match (up to 60), for sorting and filtering.
    public var allMatches: [RankedProduct] = []
    public var sources: [SourceStatus]
    /// Number of raw items dropped because they were sponsored.
    public var sponsoredRemoved: Int
    public var usedAppleModel: Bool
    /// True while slower sources are still being searched.
    public var isPartial: Bool = false

    public init(query: SearchQuery, products: [RankedProduct], allMatches: [RankedProduct]? = nil, sources: [SourceStatus],
                sponsoredRemoved: Int, usedAppleModel: Bool, isPartial: Bool = false) {
        self.query = query
        self.products = products
        self.allMatches = allMatches ?? products
        self.sources = sources
        self.sponsoredRemoved = sponsoredRemoved
        self.usedAppleModel = usedAppleModel
        self.isPartial = isPartial
    }
}
