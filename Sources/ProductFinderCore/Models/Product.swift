import Foundation

/// A product offer scraped from one store.
public struct Product: Identifiable, Hashable, Sendable {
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

    public init(
        title: String, url: URL, imageURL: URL?, price: Double?, currency: String?,
        rating: Double?, reviewCount: Int?, store: String, category: String? = nil,
        isSponsored: Bool = false, isStorePromoted: Bool = false, inStock: Bool = true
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
    }

    public var formattedPrice: String? {
        guard let price else { return nil }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = price.rounded() == price ? 0 : 2
        f.maximumFractionDigits = 2
        let n = f.string(from: NSNumber(value: price)) ?? String(price)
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
    public var approxLeiLabel: String? {
        guard let c = currency?.uppercased(), c != "RON", c != "LEI", let ron = priceRON else { return nil }
        return "≈ " + Self.lei(ron)
    }

    /// "1,149 lei" (no decimals above 100 lei).
    public static func lei(_ ron: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.maximumFractionDigits = ron >= 100 ? 0 : 2
        f.minimumFractionDigits = 0
        return (f.string(from: NSNumber(value: ron)) ?? String(Int(ron))) + " lei"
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
    /// Other stores that sell (nearly) the same product.
    public var alsoAt: [String]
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
    public var products: [RankedProduct]
    public var sources: [SourceStatus]
    /// Number of raw items dropped because they were sponsored.
    public var sponsoredRemoved: Int
    public var usedAppleModel: Bool
    /// True while slower sources are still being searched.
    public var isPartial: Bool = false

    public init(query: SearchQuery, products: [RankedProduct], sources: [SourceStatus], sponsoredRemoved: Int,
                usedAppleModel: Bool, isPartial: Bool = false) {
        self.query = query
        self.products = products
        self.sources = sources
        self.sponsoredRemoved = sponsoredRemoved
        self.usedAppleModel = usedAppleModel
        self.isPartial = isPartial
    }
}
