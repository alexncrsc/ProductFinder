import Foundation
import NaturalLanguage

/// Ranks raw store results by how well they match the query and how good they are,
/// ignoring the stores' own (paid-placement-influenced) ordering.
public struct Ranker: Sendable {
    public var maxResults: Int
    public var maxPerStore: Int
    public var useEmbeddings: Bool
    /// Listings whose offer is always kept, even next to a cheaper one of the same shop (a pasted link).
    public var pinned: Set<URL>

    public init(maxResults: Int = 10, maxPerStore: Int = 6, useEmbeddings: Bool = true, pinned: Set<URL> = []) {
        self.maxResults = maxResults
        self.maxPerStore = maxPerStore
        self.useEmbeddings = useEmbeddings
        self.pinned = pinned
    }

    // Bayesian prior: an average product is ~4.2★; it takes ~25 reviews to move away from it.
    static let priorRating = 4.2
    static let priorWeight = 25.0

    public struct Outcome: Sendable {
        public var ranked: [RankedProduct]
        /// Every good match, de-duplicated, best first (up to `maxMatches`), for sorting and filtering.
        public var allMatches: [RankedProduct] = []
        public var sponsoredRemoved: Int
        public var filteredOut: Int
    }

    public func rank(_ items: [Product], for q: SearchQuery) -> Outcome {
        let sponsored = items.filter(\.isSponsored).count
        // A pasted link is compared even when its shop is out of stock: that is when alternatives matter most.
        var pool = items.filter { (!$0.isSponsored && $0.inStock || pinned.contains($0.url)) && $0.url.scheme == "https" && !$0.title.isEmpty }
        // One listing can arrive twice (two pages of a shop link it): keep its most complete copy.
        var firstAt: [URL: Int] = [:]
        var unique: [Product] = []
        func completeness(_ p: Product) -> Int { (p.price != nil ? 4 : 0) + (p.imageURL != nil ? 2 : 0) + (p.rating != nil ? 1 : 0) }
        for p in pool {
            if let i = firstAt[p.url] {
                if completeness(p) > completeness(unique[i]) { unique[i] = p }
            } else {
                firstAt[p.url] = unique.count
                unique.append(p)
            }
        }
        pool = unique

        // Budget.
        pool = pool.filter { p in
            guard let price = p.price, let ron = Currency.toRON(price, p.currency) else {
                // Unknown price is acceptable only when no budget was given.
                return q.maxPriceRON == nil && q.minPriceRON == nil
            }
            if let mx = q.maxPriceRON, ron > mx { return false }
            if let mn = q.minPriceRON, ron < mn { return false }
            return true
        }

        let docs = pool.map { TextMatch.Doc($0.title) }
        let catDocs = pool.map { TextMatch.Doc($0.category ?? "") }

        // Negatives, and exact model codes the user named ("wh-1000xm5", "iphone 15") are mandatory.
        let mandatory = q.groups.filter { Self.isModelCode($0.display) }
        let askedVariants = Self.askedVariants(q)
        let numbered = Self.numberedModels(q)
        let lines = Self.lineVariants(q)
        // "pixel 10", "rtx 5060": the query names a device without saying "phone"; cases and screen protectors
        // for it are not what was asked (unless the query asks for one).
        let namesDevice = q.productType == nil && !q.groups.contains { g in g.forms.contains(where: Lexicon.accessoryWords.contains) }
            && Lexicon.typeEvidence.values.contains { rx in
                let f = TextMatch.fold(q.raw)
                return rx.firstMatch(in: f, range: NSRange(location: 0, length: (f as NSString).length)) != nil
            }
        var keep = [Bool](repeating: true, count: pool.count)
        for i in pool.indices {
            if namesDevice && docs[i].tokens.contains(where: Lexicon.coverWords.contains) { keep[i] = false }
            for n in q.negatives where n.forms.contains(where: docs[i].has) { keep[i] = false }
            for m in mandatory where !m.forms.contains(where: docs[i].has) && !Self.hasOrdinal(docs[i], m.display) { keep[i] = false }
            // "iphone 15" is not "iPhone 15 Pro Max": a different model of the same line.
            for m in mandatory where Self.isOtherVariant(docs[i], model: m, asked: askedVariants) { keep[i] = false }
            for (l, n) in numbered where !Self.namesNumberedModel(docs[i], line: l, number: n) { keep[i] = false }
            for (l, v) in lines where Self.isOtherLineVariant(docs[i], line: l, variant: v) { keep[i] = false }
        }

        // IDF per group over the pool, so rare (discriminative) terms count more.
        let n = Double(max(pool.count, 1))
        let idf: [Double] = q.groups.map { g in
            let df = Double(pool.indices.filter { g.forms.contains(where: docs[$0].has) || g.forms.contains(where: catDocs[$0].has) }.count)
            return log(1 + (n - df + 0.5) / (df + 0.5)) + 0.35
        }

        // Per-store calibration: stores rate differently (eMAG skews ~0.3★ higher than Amazon),
        // and review volumes differ by an order of magnitude. Compare each product to its own store.
        var storeMean: [String: Double] = [:]
        var storeCounts: [String: [Double]] = [:]
        for (store, list) in Dictionary(grouping: pool, by: \.store) {
            let rated = list.filter { $0.rating != nil && ($0.reviewCount ?? 0) >= 3 }
            if rated.count >= 5 {
                storeMean[store] = rated.map { $0.rating! }.reduce(0, +) / Double(rated.count)
            }
            storeCounts[store] = rated.map { Double($0.reviewCount!) }.sorted()
        }

        let embedding = useEmbeddings ? NLEmbedding.sentenceEmbedding(for: .english) : nil
        let accessoryQuery = q.groups.contains { g in g.forms.contains(where: { Lexicon.accessoryWords.contains($0) }) }
        let typeGroup = q.productType
        let requiredCount = q.groups.filter(Self.isRequired).count
        let asked = q.groups.flatMap(\.forms).joined(separator: " ")
        // If the query mentions any of them ("drip coffee filter bags"), the user wants that product: no exclusion.
        let otherWords = typeGroup.map(Lexicon.differentProductWords(for:)) ?? []
        let otherProduct = TextMatch.Doc(asked + " " + q.raw).hasAny(otherWords) ? [] : otherWords

        var scored: [RankedProduct] = []
        for i in pool.indices where keep[i] {
            let p = pool[i], d = docs[i], c = catDocs[i]

            // --- relevance ---
            // Half: is it the right kind of product? Half: does it have the requested features?
            var typeScore = 1.0
            var attrGot = 0.0, attrTotal = 0.0
            var matched: [String] = []
            var missingRequired = 0
            for (gi, g) in q.groups.enumerated() {
                let inTitle = g.forms.contains(where: d.has) || (g.isProductType && Lexicon.hasTypeEvidence(g.en, d))
                let inCat = !inTitle && g.forms.contains(where: c.has)
                if inTitle || inCat { matched.append(g.display) }
                else if Self.isRequired(g) { missingRequired += 1 }
                if g.isProductType {
                    typeScore = inTitle ? 1 : (inCat ? 0.8 : 0)
                } else {
                    let w = g.weight * min(idf[gi], 1.6)
                    attrTotal += w
                    attrGot += inTitle ? w : (inCat ? 0.7 * w : 0)
                }
            }
            let attrCoverage = attrTotal > 0 ? attrGot / attrTotal : 1
            let typeMatched = typeScore > 0
            // You asked for a drill: a screwdriver that is also "cordless" is not a result.
            if typeGroup != nil && !typeMatched { continue }
            // Words the app doesn't know (brands, models, rare product names) must be there: "carhartt
            // ghiozdan" is neither any Carhartt item nor any backpack. Known features (bluetooth, mechanical)
            // only lower the score when missing. Several unknown words may miss one (half in long descriptions).
            if missingRequired > Self.allowedMissing(requiredCount: requiredCount) { continue }
            // You asked for drip coffee bags: empty filter bags are a different product.
            if otherProduct.contains(where: d.has) { continue }
            var relevance: Double
            if typeGroup == nil { relevance = attrCoverage }
            else if attrTotal == 0 { relevance = typeScore }
            else { relevance = 0.5 * typeScore + 0.5 * attrCoverage }

            // The thing itself, not an accessory for it ("Husa pentru casti", "Ear pads for ...").
            if !accessoryQuery {
                let lead = d.tokens.prefix(3)
                if lead.contains(where: { Lexicon.accessoryWords.contains($0) }) && !(typeGroup?.forms.contains(where: { f in lead.contains(f) }) ?? false) {
                    relevance *= 0.35
                } else if typeGroup == nil, let forIdx = d.tokens.firstIndex(where: { $0 == "pentru" || $0 == "for" || $0.hasPrefix("compatib") }),
                          d.tokens.prefix(forIdx).contains(where: Lexicon.fitsOnWords.contains) {
                    // "pixel 8" → "OtterBox Defender Case for Google Pixel 8" is a case, not the phone.
                    relevance *= 0.35
                } else if d.tokens.contains("pentru") || d.tokens.contains("for") || d.tokens.contains("compatible") || d.tokens.contains("compatibil") {
                    // "... for Sony WH-1000XM4" style titles are often parts/accessories.
                    if let t = typeGroup, let forIdx = d.tokens.firstIndex(where: { $0 == "pentru" || $0 == "for" || $0.hasPrefix("compatib") }),
                       !t.forms.contains(where: { TextMatch.Doc(d.tokens.prefix(forIdx).joined(separator: " ")).has($0) }) {
                        relevance *= 0.6
                    }
                }
            }
            if !typeMatched { relevance *= 0.4 }

            // Semantic boost for English titles (small weight; never decisive).
            if let emb = embedding, p.region == "INTL" {
                let dist = emb.distance(between: q.storeQueryEN, and: p.title, distanceType: .cosine)
                if dist.isFinite { relevance = min(1, relevance + max(0, (1.0 - dist) - 0.35) * 0.15) }
            }

            // --- quality ---
            let quality: Double
            var reasons: [String] = []
            if let r = p.rating, let v = p.reviewCount, v > 0 {
                let vr = Double(v)
                // Shift into a common scale (store mean → 4.3★), dampened so it only corrects bias.
                let calibrated = storeMean[p.store].map { r - 0.7 * ($0 - 4.3) } ?? r
                let bayes = (vr * calibrated + Self.priorWeight * Self.priorRating) / (vr + Self.priorWeight)
                let ratingPart = min(1, max(0, (bayes - 3.5) / 1.4))       // 3.5★→0, 4.9★→1
                // Popularity: blend absolute volume with rank inside the store.
                let absolute = min(1, log10(vr + 1) / 4)                   // 10k reviews → 1
                let counts = storeCounts[p.store] ?? []
                let percentile = counts.isEmpty ? absolute : Double(counts.filter { $0 <= vr }.count) / Double(counts.count)
                let popularity = 0.5 * absolute + 0.5 * percentile
                quality = 0.7 * ratingPart + 0.3 * popularity
                reasons.append(String(format: "%.1f★ (%@ reviews)", r, Self.grouped(v)))
            } else {
                quality = 0.42 // unknown: slightly below an average rated product
            }

            var score = 0.6 * relevance + 0.4 * quality
            if p.isStorePromoted { score -= 0.02 }
            // A listing you can't judge (no price, no picture: a brand's "choose your model" page) goes after
            // the ones you can.
            if p.price == nil { score -= 0.1 }
            if p.imageURL == nil { score -= 0.05 }

            if q.preferCheap, let price = p.price, let ron = Currency.toRON(price, p.currency) {
                score += 0.08 * (1 - min(1, ron / max(1, medianPriceRON(pool))))
            }
            if let label = q.budgetLabel, p.price != nil { reasons.append("within budget (\(label))") }
            if !matched.isEmpty { reasons.insert("matches: " + matched.prefix(5).joined(separator: ", "), at: 0) }

            scored.append(RankedProduct(product: p, score: score, relevance: relevance, quality: quality,
                                        matchedTerms: matched, reasons: reasons))
        }

        // Relevance gate: keep good matches; relax if that leaves too little.
        // Strict = right product with most requested features; relaxed = right product, fewer features.
        let strict = scored.filter { $0.relevance >= 0.75 }
        let relaxed = scored.filter { $0.relevance >= 0.5 }
        var candidates = strict.count >= 5 ? strict : relaxed
        candidates.sort { $0.score > $1.score }

        // One entry per product: the same product in other shops (or other colours) becomes one of its offers.
        var merged: [RankedProduct] = []
        var mergedDocs: [TextMatch.Doc] = []
        for var c in candidates {
            let d = TextMatch.Doc(c.product.title)
            if let j = merged.indices.first(where: { Self.sameProduct(merged[$0].product, mergedDocs[$0], c.product, d) }) {
                if !merged[j].offers.contains(where: { $0.url == c.product.url }) { merged[j].offers.append(Offer(c.product)) }
                continue
            }
            guard merged.count < Self.maxMatches else { continue }
            c.offers = [Offer(c.product)]
            merged.append(c)
            mergedDocs.append(d)
        }
        // One offer per shop: its cheapest (a shop listing one product twice is not two shops) — plus the
        // pasted link's own listing, which the user must see in the comparison.
        for i in merged.indices {
            // In the link's own shop only the link counts: its other listings are other colours or sizes.
            var seen = Set(merged[i].offers.filter { pinned.contains($0.url) }.map(\.store))
            merged[i].offers = merged[i].offers.sorted(by: Offer.cheaperFirst).filter { pinned.contains($0.url) || seen.insert($0.store).inserted }
        }

        // The best few, at most `maxPerStore` from one shop.
        var final: [RankedProduct] = []
        var perStore: [String: Int] = [:]
        for m in merged {
            if perStore[m.product.store, default: 0] >= maxPerStore { continue }
            perStore[m.product.store, default: 0] += 1
            final.append(m)
            if final.count >= maxResults { break }
        }

        return Outcome(ranked: final, allMatches: merged, sponsoredRemoved: sponsored, filteredOut: items.count - sponsored - final.count)
    }

    static let maxMatches = 60

    /// The very same product, listed by another shop or in another colour. Never merged: different numbers
    /// (128 GB vs 256 GB), a part or case for it, or prices more than 2.2× apart.
    static func sameProduct(_ a: Product, _ da: TextMatch.Doc, _ b: Product, _ db: TextMatch.Doc) -> Bool {
        // A far-off price is a bundle, a kit or another product: the same barcode may differ by up to 2.2×
        // between shops, anything else by 1.8×.
        let ratio: Double? = {
            guard let pa = a.priceRON, let pb = b.priceRON, pa > 0, pb > 0 else { return nil }
            return max(pa, pb) / min(pa, pb)
        }()
        if let r = ratio, r > 2.2 { return false }
        // A barcode decides (titles may write the size differently).
        if let g1 = normalizedGTIN(a.gtin), let g2 = normalizedGTIN(b.gtin) { return g1 == g2 }
        if let r = ratio, r > 1.8 { return false }
        guard TextMatch.compatibleSpecs(da, db) else { return false }
        if isAccessoryTitle(da) != isAccessoryTitle(db) { return false }
        if TextMatch.jaccard(da, db) >= 0.8 || TextMatch.sameIgnoringColors(da, db) { return true }
        // "Casti Sony WH-1000XM5 negru" = "Sony WH-1000XM5 Wireless Noise Cancelling Headphones, Black".
        let codes = TextMatch.modelCodes(da).intersection(TextMatch.modelCodes(db))
        if !codes.isEmpty, let brand = TextMatch.brand(da), brand == TextMatch.brand(db) { return true }
        if let m1 = a.mpn?.lowercased(), let m2 = b.mpn?.lowercased(), m1.count >= 4, m1 == m2 { return true }
        return false
    }

    /// "Husa pentru …", "Ear pads for …": the title starts with an accessory word.
    static func isAccessoryTitle(_ d: TextMatch.Doc) -> Bool {
        d.tokens.prefix(3).contains { Lexicon.accessoryWords.contains($0) }
    }

    /// EAN-13 and UPC-A (12 digits) name the same product: compare as 13 digits.
    static func normalizedGTIN(_ g: String?) -> String? {
        guard let g else { return nil }
        let digits = g.filter(\.isNumber)
        guard digits.count >= 8, Set(digits) != ["0"] else { return nil }
        return digits.count < 13 ? String(repeating: "0", count: 13 - digits.count) + digits : String(digits.suffix(13))
    }

    /// A word the lexicon doesn't know: a brand, model or rare product name the user typed on purpose.
    static func isRequired(_ g: TermGroup) -> Bool {
        !g.isProductType && !Lexicon.softTerms.contains(g.en) && !g.forms.contains(where: Lexicon.knownForms.contains)
    }

    /// Variant words the user typed ("iphone 15 pro max" → pro, max).
    static func askedVariants(_ q: SearchQuery) -> Set<String> {
        Set(q.groups.flatMap { $0.forms.flatMap { TextMatch.tokens($0) } }).intersection(Lexicon.variantWords)
    }

    /// True when every mention of the model in the title is followed by variant words other than the ones asked:
    /// asked "iphone 15" → "iPhone 15 Pro" is another phone; "Husa iPhone 15 / 15 Pro" still fits an iPhone 15.
    static func isOtherVariant(_ d: TextMatch.Doc, model: TermGroup, asked: Set<String>) -> Bool {
        let forms = model.forms.map { $0.replacingOccurrences(of: "-", with: "") }.filter { !$0.isEmpty }
        func isModel(_ t: String) -> Bool {
            let n = t.replacingOccurrences(of: "-", with: "")
            return forms.contains { f in
                n == f || (n.hasPrefix(f) && n.count - f.count <= 2 && f.last?.isLetter == true
                           && n.dropFirst(f.count).allSatisfy(\.isLetter))
            }
        }
        var mentioned = false
        for i in d.tokens.indices where isModel(d.tokens[i]) {
            mentioned = true
            // Variant words on either side: "iPhone 15 Pro", "AirPods Pro 2".
            var run: Set<String> = []
            var j = i + 1
            while j < d.tokens.count, Lexicon.variantWords.contains(d.tokens[j]) { run.insert(d.tokens[j]); j += 1 }
            var k = i - 1
            while k >= 0, Lexicon.variantWords.contains(d.tokens[k]) { run.insert(d.tokens[k]); k -= 1 }
            if run == asked { return false }
        }
        return mentioned
    }

    /// A bare number names a model only right after its line: "pixel 8" is "Pixel 8", not the "8" GB of a
    /// "Pixel 8a (8/128GB)". Pairs (line, number) from the query; brands and product words are not lines
    /// ("monitor lg 27" means 27 inches).
    static func numberedModels(_ q: SearchQuery) -> [(line: String, number: String)] {
        let toks = TextMatch.tokens(TextMatch.fold(q.raw))
        var out: [(String, String)] = []
        for (i, t) in toks.enumerated() where t.count <= 2 && t.allSatisfy(\.isNumber) {
            var j = i - 1
            while j >= 0, Lexicon.variantWords.contains(toks[j]) { j -= 1 }
            guard j >= 0 else { continue }
            let line = toks[j]
            // A company name before a number with a product type is a size ("monitor lg 27", "tv samsung 55");
            // without one it is a model line ("pixel 8", "xiaomi 14").
            guard line.count >= 3, line.allSatisfy(\.isLetter), !(Brands.all.contains(line) && q.productType != nil), !Lexicon.stopwords.contains(line),
                  !Lexicon.entries.contains(where: { $0.isProductType && $0.allForms.contains(line) }) else { continue }
            out.append((line, t))
        }
        return out
    }

    /// True only for "line [variant words] number": not "Pixel 8a", "Redmi 14C", nor "Buds Pro 2" for "airpods pro 2"
    /// (a bare number and a variant word say too little; the line name must be there).
    static func namesNumberedModel(_ d: TextMatch.Doc, line: String, number: String) -> Bool {
        guard d.tokens.contains(line) else { return false }
        let forms: Set<String> = [number, number + "st", number + "nd", number + "rd", number + "th"]
        for i in d.tokens.indices where forms.contains(d.tokens[i]) {
            var j = i - 1
            while j >= 0, Lexicon.variantWords.contains(d.tokens[j]) { j -= 1 }
            if j >= 0, d.tokens[j] == line { return true }
        }
        return false
    }

    /// "macbook air": a title naming "MacBook Pro" (and never "MacBook Air") is another product.
    static func lineVariants(_ q: SearchQuery) -> [(line: String, variant: String)] {
        let toks = TextMatch.tokens(TextMatch.fold(q.raw))
        return toks.indices.dropLast().compactMap { i in
            let l = toks[i], v = toks[i + 1]
            guard Lexicon.lineVariantWords.contains(v), !Lexicon.lineVariantWords.contains(l), l.count >= 3,
                  l.allSatisfy(\.isLetter), !Lexicon.stopwords.contains(l) else { return nil }
            return (l, v)
        }
    }

    static func isOtherLineVariant(_ d: TextMatch.Doc, line: String, variant: String) -> Bool {
        var other = false
        for i in d.tokens.indices.dropLast() where d.tokens[i] == line {
            let next = d.tokens[i + 1]
            if next == variant { return false }
            if Lexicon.lineVariantWords.contains(next) { other = true }
        }
        return other
    }

    /// "AirPods Pro (2nd generation)" names model 2.
    static func hasOrdinal(_ d: TextMatch.Doc, _ number: String) -> Bool {
        guard number.allSatisfy(\.isNumber) else { return false }
        return d.tokens.contains { ["st", "nd", "rd", "th"].map { number + $0 }.contains($0) }
    }

    static func allowedMissing(requiredCount n: Int) -> Int {
        n <= 2 ? 0 : (n <= 4 ? 1 : n / 2)
    }

    /// "wh-1000xm5", "rtx4070", "15" (as in iPhone 15) — but not sizes like "5l", "65w", "16gb".
    static func isModelCode(_ term: String) -> Bool {
        guard term.rangeOfCharacter(from: .decimalDigits) != nil else { return false }
        if term.range(of: #"^\d+(\.\d+)?(l|ml|kg|g|w|kw|mah|gb|tb|mb|hz|in|cm|mm|m|v|mp|db|k|p)$"#, options: .regularExpression) != nil { return false }
        return true
    }

    func medianPriceRON(_ list: [Product]) -> Double {
        let v = list.compactMap { p in p.price.flatMap { Currency.toRON($0, p.currency) } }.sorted()
        return v.isEmpty ? 1 : v[v.count / 2]
    }

    static func grouped(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }
}

extension Product {
    /// "RO" for shops in Romania (and Moldova), "INTL" otherwise.
    public var region: String {
        if store.hasPrefix("Amazon") { return "INTL" }
        // Shops found on the web are named by their domain.
        if store.contains(".") { return store.hasSuffix(".ro") || store.hasSuffix(".md") ? "RO" : "INTL" }
        return "RO"
    }
}
