import Foundation

/// How the user wants to see the matches: order and filters. Applied in the app over `SearchResult.allMatches`.
public enum ResultSort: String, CaseIterable, Sendable {
    case best, priceLow, priceHigh, unitPrice, rating

    public var label: String {
        switch self {
        case .best: return "Best match"
        case .priceLow: return "Price: low to high"
        case .priceHigh: return "Price: high to low"
        case .unitPrice: return "Price per kg / litre"
        case .rating: return "Best rated"
        }
    }
}

public struct ResultFilter: Equatable, Sendable {
    /// Only these shops; empty = every shop.
    public var stores: Set<String> = []
    public var onlyRomania = false
    public var minLei: Double?
    public var maxLei: Double?
    public var onlyRated = false

    public init() {}

    public var isActive: Bool { !stores.isEmpty || onlyRomania || minLei != nil || maxLei != nil || onlyRated }
    public var activeCount: Int {
        [!stores.isEmpty, onlyRomania, minLei != nil || maxLei != nil, onlyRated].filter { $0 }.count
    }

    public func matches(_ r: RankedProduct) -> Bool {
        let p = r.product
        if !stores.isEmpty && !stores.contains(p.store) && !r.offers.contains(where: { stores.contains($0.store) }) { return false }
        if onlyRomania && p.region != "RO" && !r.offers.contains(where: { Product.isRomanianStore($0.store) }) { return false }
        if onlyRated && p.rating == nil { return false }
        if minLei != nil || maxLei != nil {
            guard let lei = r.lowestPriceRON else { return false }
            if let mn = minLei, lei < mn { return false }
            if let mx = maxLei, lei > mx { return false }
        }
        return true
    }
}

public enum ResultOrdering {
    /// The products to show: the ranked best few when nothing is chosen; otherwise every match, filtered and sorted.
    public static func apply(_ r: SearchResult, sort: ResultSort, filter: ResultFilter) -> [RankedProduct] {
        if sort == .best && !filter.isActive { return r.products }
        var list = r.allMatches.filter(filter.matches)
        switch sort {
        case .best:
            break
        case .priceLow:
            list = stable(list) { a, b in order(a.lowestPriceRON, b.lowestPriceRON, ascending: true) }
        case .priceHigh:
            list = stable(list) { a, b in order(a.lowestPriceRON, b.lowestPriceRON, ascending: false) }
        case .unitPrice:
            list = stable(list) { a, b in order(a.product.unitPrice?.lei, b.product.unitPrice?.lei, ascending: true) }
        case .rating:
            list = stable(list) { a, b in
                // Same Bayesian idea as the ranking: many good reviews beat a few perfect ones.
                order(bayes(a.product), bayes(b.product), ascending: false)
            }
        }
        return list
    }

    static func bayes(_ p: Product) -> Double? {
        guard let r = p.rating, let n = p.reviewCount, n > 0 else { return nil }
        return (Double(n) * r + 25 * 4.2) / (Double(n) + 25)
    }

    /// Unknown values last; ties keep the best-match order.
    static func order(_ a: Double?, _ b: Double?, ascending: Bool) -> Bool? {
        switch (a, b) {
        case let (x?, y?): return x == y ? nil : (ascending ? x < y : x > y)
        case (_?, nil): return true
        case (nil, _?): return false
        default: return nil
        }
    }

    static func stable(_ list: [RankedProduct], _ less: (RankedProduct, RankedProduct) -> Bool?) -> [RankedProduct] {
        list.enumerated().sorted { a, b in less(a.element, b.element) ?? (a.offset < b.offset) }.map(\.element)
    }
}

extension Product {
    /// Price per kg or litre from the size in the title: "Cafea boabe 250 g" at 39,76 lei → 159,04 lei/kg;
    /// "Bere 6 x 330 ml" → per litre. Nil without a price or a size.
    public var unitPrice: (lei: Double, unit: String)? {
        guard let lei = priceRON, lei > 0 else { return nil }
        let t = TextMatch.fold(title)
        let ns = t as NSString
        let pack = Self.packSize, single = Self.singleSize
        var count = 1.0, amount: Double?, unit = ""
        if let m = pack.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) {
            count = Double(ns.substring(with: m.range(at: 1))) ?? 1
            amount = Double(ns.substring(with: m.range(at: 2)))
            unit = ns.substring(with: m.range(at: 3))
        } else if let m = single.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) {
            amount = Double(ns.substring(with: m.range(at: 1)))
            unit = ns.substring(with: m.range(at: 2))
        }
        guard let a = amount, a > 0 else { return nil }
        let base: Double, label: String
        switch unit {
        case "g": base = a / 1000; label = "kg"
        case "kg": base = a; label = "kg"
        case "ml": base = a / 1000; label = "l"
        default: base = a; label = "l"
        }
        let total = base * count
        // Sizes outside 10 g … 50 kg are not package sizes ("5l air fryer" is, but it is not food: still fine).
        guard total >= 0.01, total <= 50 else { return nil }
        return (lei / total, label)
    }

    // "6x330ml", "6 x 330ml", "2 x 1kg"
    private static let packSize = try! NSRegularExpression(pattern: #"\b(\d{1,2})\s*x\s*(\d+(?:\.\d+)?)(kg|g|ml|l)\b"#)
    private static let singleSize = try! NSRegularExpression(pattern: #"\b(\d+(?:\.\d+)?)(kg|g|ml|l)\b"#)

    /// "159 lei/kg"
    public var unitPriceLabel: String? {
        unitPrice.map { Product.lei($0.lei).replacingOccurrences(of: " lei", with: "") + " lei/" + $0.unit }
    }

    /// Shops in Romania: the named Romanian stores and web shops on .ro / .md.
    public static func isRomanianStore(_ store: String) -> Bool {
        if store.hasPrefix("Amazon") { return false }
        if store.contains(".") { return store.hasSuffix(".ro") || store.hasSuffix(".md") }
        return true
    }
}
