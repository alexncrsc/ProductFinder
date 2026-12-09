import Foundation

/// One concept from the query, with every surface form that counts as a match.
public struct TermGroup: Hashable, Sendable {
    public var display: String
    public var forms: [String]      // folded
    public var en: String           // preferred English search form
    public var ro: String           // preferred Romanian search form
    public var isProductType: Bool
    public var weight: Double

    public init(display: String, forms: [String], en: String, ro: String, isProductType: Bool, weight: Double) {
        self.display = display
        self.forms = forms
        self.en = en
        self.ro = ro
        self.isProductType = isProductType
        self.weight = weight
    }
}

/// The structured form of what the user typed.
public struct SearchQuery: Hashable, Sendable {
    public var raw: String
    public var groups: [TermGroup]
    public var negatives: [TermGroup]
    /// Budget bounds, always in RON.
    public var minPriceRON: Double?
    public var maxPriceRON: Double?
    public var budgetLabel: String?
    public var preferCheap: Bool
    /// Text sent to Romanian stores.
    public var storeQueryRO: String
    /// Text sent to international (English) stores.
    public var storeQueryEN: String
    public var interpretedByAppleModel: Bool = false

    public var productType: TermGroup? { groups.first(where: \.isProductType) }
    public var isEmpty: Bool { groups.isEmpty }
}

public enum Currency {
    /// Approximate RON rates, only used for budget filtering across stores.
    static let toRON: [String: Double] = ["RON": 1, "EUR": 5.05, "USD": 4.40, "GBP": 5.90]

    public static func toRON(_ amount: Double, _ currency: String?) -> Double? {
        guard let rate = toRON[(currency ?? "RON").uppercased()] else { return nil }
        return amount * rate
    }

    static func code(for token: String) -> String? {
        switch token.lowercased() {
        case "lei", "ron", "leu": return "RON"
        case "€", "eur", "euro", "euros", "eu": return "EUR"
        case "$", "usd", "dollars", "dolari", "dollar": return "USD"
        case "£", "gbp", "pounds", "lire": return "GBP"
        default: return nil
        }
    }
}

public enum QueryParser {
    public static func parse(_ raw: String) -> SearchQuery {
        // 1) Budget (on lightly normalized text so currency symbols survive).
        var text = raw.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US"))
        let budget = extractBudget(&text)

        // 2) Negatives: "without X", "fara X", "no X", "-X"  (but "fara fir" means wireless).
        var folded = TextMatch.fold(text)
        folded = folded.replacingOccurrences(of: #"\bfara fir(e)?\b"#, with: "wireless", options: .regularExpression)
        var negatives: [TermGroup] = []
        let negPattern = #"(?:^|\s)(?:(?:without|w/o|no|not|fara)\s+|-)([\p{L}\p{N}\-]+(?:\s+[\p{L}\p{N}\-]+)?)"#
        if let re = try? NSRegularExpression(pattern: negPattern) {
            let ns = folded as NSString
            var removals: [NSRange] = []
            var keepBack: [String] = []
            for m in re.matches(in: folded, range: NSRange(location: 0, length: ns.length)) {
                let phrase = ns.substring(with: m.range(at: 1))
                // Prefer a lexicon concept if the phrase starts with one; else the first word.
                if let (entry, form) = lexiconPrefix(of: phrase) {
                    negatives.append(group(from: entry, matchedForm: form))
                    let consumed = form.split(separator: " ").count
                    let rest = phrase.split(separator: " ").dropFirst(consumed).joined(separator: " ")
                    removals.append(m.range)
                    if !rest.isEmpty { keepBack.append(rest) }
                } else {
                    let words = phrase.split(separator: " ").map(String.init)
                    let w = words[0]
                    if Lexicon.stopwords.contains(w) || w.count < 2 { continue }
                    negatives.append(TermGroup(display: w, forms: [w], en: w, ro: w, isProductType: false, weight: 1))
                    removals.append(m.range)
                    if words.count > 1 { keepBack.append(words[1]) }
                }
            }
            var mutable = ns
            for r in removals.reversed() { mutable = mutable.replacingCharacters(in: r, with: " ") as NSString }
            folded = (mutable as String) + (keepBack.isEmpty ? "" : " " + keepBack.joined(separator: " "))
        }

        // 3) Lexicon concepts, longest forms first.
        var groups: [(pos: Int, group: TermGroup)] = []
        var work = " " + folded + " "
        var seenEntries = Set<Int>()
        for (form, idx) in Lexicon.formIndex {
            let needle = " " + form + " "
            while let r = work.range(of: needle) {
                let pos = work.distance(from: work.startIndex, to: r.lowerBound)
                if !seenEntries.contains(idx) {
                    seenEntries.insert(idx)
                    groups.append((pos, group(from: Lexicon.entries[idx], matchedForm: form)))
                }
                work.replaceSubrange(r, with: " " + String(repeating: "_", count: max(1, form.count - 1)) + " ")
            }
        }

        // 4) Remaining free words (brands, models, sizes).
        var preferCheap = false
        var offset = 0
        for tok in work.split(separator: " ", omittingEmptySubsequences: false) {
            let t = String(tok)
            defer { offset += t.count + 1 }
            guard !t.isEmpty, !t.hasPrefix("_") else { continue }
            if Lexicon.cheapWords.contains(t) { preferCheap = true; continue }
            if Lexicon.stopwords.contains(t) { continue }
            let w = t.trimmingCharacters(in: CharacterSet(charactersIn: "-.+"))
            guard w.count >= 2 || w.rangeOfCharacter(from: .decimalDigits) != nil else { continue }
            guard !groups.contains(where: { $0.group.forms.contains(w) }) else { continue }
            let hasDigit = w.rangeOfCharacter(from: .decimalDigits) != nil
            if let brand = Brands.correction(for: w) {
                // A misspelled brand: search the shops for the right spelling, match titles with either.
                groups.append((offset, TermGroup(display: brand, forms: [brand, w], en: brand, ro: brand, isProductType: false, weight: 2.0)))
                continue
            }
            groups.append((offset, TermGroup(display: w, forms: [w], en: w, ro: w, isProductType: false, weight: hasDigit ? 1.5 : 2.0)))
        }

        groups.sort { $0.pos < $1.pos }
        var ordered = groups.map(\.group)

        // 5) Choose the single product type: before "for/pentru" if present; English modifier-noun order → last;
        //    Romanian noun-first order → first.
        let typeIdx = ordered.indices.filter { ordered[$0].isProductType }
        if typeIdx.count > 1 {
            let isEnglish = englishScore(TextMatch.fold(raw)) > 0
            let chosen: Int
            if folded.contains(" for ") || folded.contains(" pentru ") || folded.hasPrefix("for ") {
                let splitWord = folded.contains(" pentru ") ? " pentru " : " for "
                let head = folded.components(separatedBy: splitWord).first ?? folded
                let headDoc = TextMatch.Doc(head)
                chosen = typeIdx.last(where: { ordered[$0].forms.contains(where: headDoc.has) }) ?? typeIdx[0]
            } else {
                chosen = isEnglish ? typeIdx.last! : typeIdx.first!
            }
            for i in typeIdx where i != chosen {
                ordered[i].isProductType = false
                ordered[i].weight = 1.5
            }
        }

        var q = SearchQuery(
            raw: raw, groups: ordered, negatives: negatives,
            minPriceRON: budget.min, maxPriceRON: budget.max, budgetLabel: budget.label,
            preferCheap: preferCheap, storeQueryRO: "", storeQueryEN: "")
        buildStoreQueries(&q)
        return q
    }

    /// Fill per-store search strings from the groups (product type first, then up to 5 more terms).
    public static func buildStoreQueries(_ q: inout SearchQuery) {
        var ordered = q.groups
        if let t = ordered.firstIndex(where: \.isProductType) {
            let g = ordered.remove(at: t)
            ordered.insert(g, at: 0)
        }
        // Colors and audience words narrow store search too much; keep them for ranking only.
        let core = ordered.filter { !Lexicon.softTerms.contains($0.en) }.prefix(q.interpretedByAppleModel ? 3 : 6)
        q.storeQueryRO = core.map(\.ro).joined(separator: " ")
        q.storeQueryEN = core.map(\.en).joined(separator: " ")
        if q.storeQueryRO.isEmpty { q.storeQueryRO = TextMatch.fold(q.raw) }
        if q.storeQueryEN.isEmpty { q.storeQueryEN = TextMatch.fold(q.raw) }
    }

    // MARK: helpers

    static func group(from e: LexiconEntry, matchedForm: String) -> TermGroup {
        TermGroup(display: matchedForm, forms: e.allForms, en: e.en[0], ro: e.ro[0],
                  isProductType: e.isProductType, weight: e.isProductType ? 3.0 : 1.5)
    }

    static func lexiconPrefix(of phrase: String) -> (LexiconEntry, String)? {
        for (form, idx) in Lexicon.formIndex where phrase == form || phrase.hasPrefix(form + " ") {
            return (Lexicon.entries[idx], form)
        }
        return nil
    }

    static func englishScore(_ folded: String) -> Int {
        let en: Set<String> = ["for", "with", "the", "and", "under", "without", "best", "cheap", "below", "over", "good", "my", "that", "is"]
        let ro: Set<String> = ["pentru", "cu", "si", "sub", "fara", "ieftin", "ieftina", "de", "la", "care", "sa", "mai", "pana", "intre", "un", "o"]
        let toks = TextMatch.tokens(folded)
        var score = toks.filter(en.contains).count - toks.filter(ro.contains).count
        // Lexicon words that exist only in one language.
        for t in toks {
            for e in Lexicon.entries {
                let inEN = e.en.contains(t), inRO = e.ro.contains(t)
                if inEN && !inRO { score += 1 } else if inRO && !inEN { score -= 1 }
            }
        }
        return score
    }

    struct Budget { var min: Double?; var max: Double?; var label: String? }

    /// Finds and removes budget phrases. Returns bounds in RON.
    static func extractBudget(_ text: inout String) -> Budget {
        let num = #"(\d+(?:[.,]\d{3})*(?:[.,]\d+)?)\s*(k)?"#
        let cur = #"\s*(lei|ron|leu|€|eur|euro|euros|\$|usd|dollars|dolari|£|gbp)?"#
        let curPre = #"(€|\$|£)?\s*"#
        var result = Budget()

        func value(_ s: String, k: Bool) -> Double? {
            var t = s
            // "1.500" / "1,500" thousands → 1500 ; "4,5" decimal → 4.5
            if t.range(of: #"^\d{1,3}([.,]\d{3})+$"#, options: .regularExpression) != nil {
                t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")
            } else {
                t = t.replacingOccurrences(of: ",", with: ".")
            }
            guard let v = Double(t) else { return nil }
            return k ? v * 1000 : v
        }
        func ron(_ v: Double, _ c1: String?, _ c2: String?) -> Double {
            let code = Currency.code(for: c1 ?? "") ?? Currency.code(for: c2 ?? "") ?? "RON"
            return Currency.toRON(v, code) ?? v
        }
        func label(_ v: Double, _ c1: String?, _ c2: String?) -> String {
            let code = Currency.code(for: c1 ?? "") ?? Currency.code(for: c2 ?? "") ?? "RON"
            let n = v.rounded() == v ? String(Int(v)) : String(v)
            switch code { case "EUR": return "€\(n)"; case "USD": return "$\(n)"; case "GBP": return "£\(n)"; default: return "\(n) lei" }
        }

        func run(_ pattern: String, _ handle: ([String?]) -> Void) {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return }
            let ns = text as NSString
            let ms = re.matches(in: text, range: NSRange(location: 0, length: ns.length))
            guard let m = ms.first else { return }
            var caps: [String?] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                caps.append(r.location == NSNotFound ? nil : ns.substring(with: r))
            }
            handle(caps)
            text = ns.replacingCharacters(in: m.range, with: " ")
        }

        // Range: "between 100 and 300 lei", "intre 100 si 300", "de la 100 la 300", "100-300 lei"
        run(#"(?:between|intre|de la|from)\s+"# + curPre + num + cur + #"\s+(?:and|si|la|to|-)\s+"# + curPre + num + cur) { c in
            let curTok = c[8] ?? c[4] ?? c[5] ?? c[1]
            if let a = value(c[2] ?? "", k: c[3] != nil), let b = value(c[6] ?? "", k: c[7] != nil) {
                result.min = ron(min(a, b), curTok, nil)
                result.max = ron(max(a, b), curTok, nil)
                result.label = "\(label(min(a, b), curTok, nil))–\(label(max(a, b), curTok, nil))"
            }
        }
        if result.max == nil {
            run(curPre + #"(\d+(?:[.,]\d+)?)\s*(k)?\s*-\s*"# + curPre + num + cur + #"(?=\s|$)"#) { c in
                let curTok = c[7] ?? c[1] ?? c[4]
                guard curTok != nil else { return } // "100-300" alone may be a model number
                if let a = value(c[2] ?? "", k: c[3] != nil), let b = value(c[5] ?? "", k: c[6] != nil) {
                    result.min = ron(min(a, b), curTok, nil)
                    result.max = ron(max(a, b), curTok, nil)
                    result.label = "\(label(min(a, b), curTok, nil))–\(label(max(a, b), curTok, nil))"
                }
            }
        }
        // Max
        if result.max == nil {
            run(#"(?:under|below|less than|cheaper than|max(?:imum)?|up to|at most|sub|pana (?:in|la)|maxim|<=?|budget(?: of)?|buget(?: de)?)\s*"# + curPre + num + cur) { c in
                if let v = value(c[2] ?? "", k: c[3] != nil) {
                    result.max = ron(v, c[4], c[1]); result.label = "≤ " + label(v, c[4], c[1])
                }
            }
        }
        // Min
        if result.min == nil {
            run(#"(?:over|above|more than|min(?:imum)?|at least|peste|minim|>=?)\s*"# + curPre + num + cur) { c in
                // "over 5l" is a size, not a price: require a currency for min unless the number is big.
                if let v = value(c[2] ?? "", k: c[3] != nil), (c[4] != nil || c[1] != nil || v >= 50) {
                    result.min = ron(v, c[4], c[1]); result.label = (result.label.map { $0 + ", " } ?? "") + "≥ " + label(v, c[4], c[1])
                }
            }
        }
        // Bare "500 lei" / "€200" / "around 300 lei" → treat as a ceiling with 15% tolerance.
        if result.max == nil && result.min == nil {
            run(#"(?:around|about|aprox(?:imativ)?|in jur de|~)?\s*(€|\$|£)\s*"# + num) { c in
                if let v = value(c[2] ?? "", k: c[3] != nil) { result.max = ron(v * 1.15, c[1], nil); result.label = "≈ " + label(v, c[1], nil) }
            }
            if result.max == nil {
                run(#"(?:around|about|aprox(?:imativ)?|in jur de|~)?\s*"# + num + #"\s*(lei|ron|eur|euro|euros|usd|dollars|dolari|gbp)\b"#) { c in
                    if let v = value(c[1] ?? "", k: c[2] != nil) { result.max = ron(v * 1.15, c[3], nil); result.label = "≈ " + label(v, c[3], nil) }
                }
            }
        }
        return result
    }
}
