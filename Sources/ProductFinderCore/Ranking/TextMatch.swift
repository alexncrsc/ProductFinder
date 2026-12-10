import Foundation

/// Text normalization and fuzzy term matching shared by the parser and ranker.
public enum TextMatch {
    /// Lowercase, strip diacritics, unify separators, glue numbers to units ("5 l" → "5l", "5,5 L" → "5.5l").
    public static func fold(_ s: String) -> String {
        var t = s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
        // Romanian cedilla variants that folding can miss.
        t = t.replacingOccurrences(of: "ş", with: "s").replacingOccurrences(of: "ţ", with: "t")
        // Decimal comma between digits → dot.
        t = t.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        // Glue number + unit.
        t = t.replacingOccurrences(
            of: #"(\d)\s+(l|litri|litre|liters|litres|ml|kg|g|w|kw|mah|gb|tb|mb|hz|inch|inchi|in|cm|mm|m|v|mp|db)\b"#,
            with: "$1$2", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(\d)(litri|litre|liters|litres)\b"#, with: "$1l", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(\d)(inchi|inch)\b"#, with: "$1in", options: .regularExpression)
        // "Galaxy S24+" / "S24 +" → "s24 plus", so the Plus model is told apart from the S24.
        t = t.replacingOccurrences(of: #"(\d)\s*\+(?=\s|$|[,;)/|])"#, with: "$1 plus", options: .regularExpression)
        // Separators to spaces (keep '-' inside words like "usb-c", "over-ear", '.' inside numbers).
        t = t.replacingOccurrences(of: #"[^\p{L}\p{N}\-\.\+#]+"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?<!\d)\.|\.(?!\d)"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    public static func tokens(_ folded: String) -> [String] {
        folded.split(separator: " ").map(String.init).filter { !$0.isEmpty }
    }

    /// Light stemming for EN/RO so "headphones"~"headphone", "tastatura"~"tastaturi", "casti"~"castile".
    static func stem(_ w: String) -> String {
        guard w.count > 4, w.rangeOfCharacter(from: .decimalDigits) == nil else { return w }
        let suffixes = ["ilor", "elor", "urile", "ele", "ile", "ul", "ului", "lor", "uri", "es", "s", "a", "e", "i", "ii", "le"]
        for suf in suffixes where w.hasSuffix(suf) && w.count - suf.count >= 4 {
            return String(w.dropLast(suf.count))
        }
        return w
    }

    /// Same word in a different form: "headphone"~"headphones", "tastatura"~"tastaturi", "casti"~"castile".
    /// Deliberately strict so "mouse" does not match "mousepad" and "case" does not match "casti".
    static func similarWord(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard a.count >= 4, b.count >= 4,
              a.rangeOfCharacter(from: .decimalDigits) == nil, b.rangeOfCharacter(from: .decimalDigits) == nil else { return false }
        let (s, l) = a.count <= b.count ? (a, b) : (b, a)
        let cp = zip(s, l).prefix(while: { $0 == $1 }).count
        if cp == s.count && l.count - s.count <= 2 { return true }          // plural / article suffix
        return cp >= max(5, l.count - 2) && cp >= s.count - 1                // ending vowel changes
    }

    /// Does `term` (one or more words, already folded) occur in the folded text tokens?
    /// Multi-word terms must appear as a phrase (with stem tolerance per word, up to 3 extra words in between).
    public static func contains(term: String, inTokens toks: [String], stems: [String]) -> Bool {
        let parts = tokens(term)
        guard !parts.isEmpty, toks.count >= parts.count else { return false }
        let partStems = parts.map(stem)
        if parts.count == 1, parts[0].rangeOfCharacter(from: .decimalDigits) != nil,
           parts[0].rangeOfCharacter(from: .letters) != nil {
            // Model codes: "wh-1000xm5" matches "WH-1000XM5B", "WH1000XM5", "WH 1000XM5".
            let norm = { (s: String) in s.replacingOccurrences(of: "-", with: "") }
            let target = norm(parts[0])
            func ok(_ cand: String) -> Bool {
                guard cand.hasPrefix(target) else { return false }
                let extra = cand.dropFirst(target.count)
                return extra.count <= 2 && extra.allSatisfy(\.isLetter)
            }
            for i in toks.indices {
                if ok(norm(toks[i])) { return true }
                if i + 1 < toks.count, ok(norm(toks[i] + toks[i + 1])) { return true }
            }
            return false
        }
        if parts.count == 1 {
            let p = parts[0], ps = partStems[0]
            // A bare number matches a screen size: "monitor lg 27" → "27 inch" (folded to "27in").
            let inches = p.allSatisfy(\.isNumber) ? p + "in" : nil
            for (i, t) in toks.enumerated() {
                if t == p || stems[i] == ps || similarWord(t, p) || t == inches { return true }
                // hyphenated product tokens: "over-ear" vs "ear", "usb-c"
                if t.contains("-"), t.split(separator: "-").contains(where: { String($0) == p }) , p.count >= 3 { return true }
            }
            return false
        }
        // phrase
        let joined = toks.joined(separator: " ")
        if joined.contains(term) { return true }
        outer: for i in 0...(toks.count - parts.count) {
            for j in 0..<parts.count {
                if !(toks[i + j] == parts[j] || stems[i + j] == partStems[j] || similarWord(toks[i + j], parts[j])) { continue outer }
            }
            return true
        }
        // Loose phrase: same words, same order, a few words apart ("hrana pisici" ~ "hrana uscata pentru pisici").
        func same(_ i: Int, _ j: Int) -> Bool { toks[i] == parts[j] || stems[i] == partStems[j] || similarWord(toks[i], parts[j]) }
        for start in toks.indices where same(start, 0) {
            var j = 1, i = start + 1
            let limit = min(toks.count, start + parts.count + 3)
            while i < limit && j < parts.count {
                if same(i, j) { j += 1 }
                i += 1
            }
            if j == parts.count { return true }
        }
        return false
    }

    /// Prepared text for repeated matching.
    public struct Doc: Sendable {
        public let folded: String
        public let tokens: [String]
        public let stems: [String]
        public init(_ text: String) {
            folded = TextMatch.fold(text)
            tokens = TextMatch.tokens(folded)
            stems = tokens.map(TextMatch.stem)
        }
        public func has(_ term: String) -> Bool {
            TextMatch.contains(term: term, inTokens: tokens, stems: stems)
        }
        public func hasAny(_ terms: [String]) -> Bool { terms.contains(where: has) }
    }

    /// Numbers, sizes and model codes in a title: "128gb", "s24", "15", "1.5l".
    static func specTokens(_ d: Doc) -> Set<String> {
        Set(d.tokens.filter { $0.rangeOfCharacter(from: .decimalDigits) != nil }.map { $0.replacingOccurrences(of: "-", with: "") })
    }

    /// False when each title has a number the other lacks: "iPhone 15 128GB" vs "iPhone 15 256GB", "S24" vs "S23".
    /// A title that only leaves details out ("128GB" vs "8GB RAM 128GB") is still compatible.
    public static func compatibleSpecs(_ a: Doc, _ b: Doc) -> Bool {
        let sa = specTokens(a), sb = specTokens(b)
        return sa.isSubset(of: sb) || sb.isSubset(of: sa)
    }

    /// Token-set Jaccard similarity, used for de-duplication across stores.
    public static func jaccard(_ a: Doc, _ b: Doc) -> Double {
        let sa = Set(a.stems), sb = Set(b.stems)
        guard !sa.isEmpty, !sb.isEmpty else { return 0 }
        return Double(sa.intersection(sb).count) / Double(sa.union(sb).count)
    }
}
