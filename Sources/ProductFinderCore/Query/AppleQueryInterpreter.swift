import Foundation
import FoundationModels

/// Optional: uses Apple's built-in on-device model (Apple Intelligence) to understand long,
/// conversational descriptions. Free, local, nothing to download. If it is unavailable,
/// slow, or returns something odd, the rule-based query is used unchanged.
///
/// Only the model's *understanding* is used (what product, which features, in English).
/// Translation to Romanian goes through the built-in lexicon, which is more reliable than
/// the small model's Romanian. Its "exclude" ideas are not used: in testing it excluded
/// essential things (e.g. "bluetooth" for wireless earbuds).
public enum AppleQueryInterpreter {
    public static var isAvailable: Bool {
        guard #available(macOS 26, *) else { return false }
        return Model.isAvailable
    }

    public static var availabilityDescription: String {
        guard #available(macOS 26, *) else { return "Needs macOS 26 with Apple Intelligence" }
        return Model.availabilityDescription
    }

    /// Worth asking the model only for descriptive queries, not for "sony wh-1000xm5".
    /// Only conversational descriptions ("quiet coffee machine for the office, not expensive") go to the model.
    /// Keyword searches ("cafea boabe lavazza crema e aroma") are already understood exactly, and faster.
    public static func shouldInterpret(_ q: SearchQuery) -> Bool {
        let all = TextMatch.tokens(TextMatch.fold(q.raw))
        let words = all.filter { !Lexicon.stopwords.contains($0) }
        let connectors = all.count - words.count
        return (words.count >= 5 && connectors >= 2) || (q.productType == nil && words.count >= 3)
    }

    /// A specific product the user literally wrote ("cafea boabe", "coffee machine"), not one guessed from
    /// scattered words ("coffee from beans") or a single generic word ("a machine that makes coffee").
    static func literalProductType(_ q: SearchQuery) -> TermGroup? {
        guard let t = q.productType else { return nil }
        let text = " " + TextMatch.tokens(TextMatch.fold(q.raw)).joined(separator: " ") + " "
        return t.forms.contains { TextMatch.tokens($0).count >= 2 && text.contains(" " + $0 + " ") } ? t : nil
    }

    static let instructions = """
    You turn a shopper's description (English or Romanian) into product search terms in English. \
    Reply ONLY with these two lines, nothing else:
    PRODUCT: <the product to buy, 1-3 English words as written in shop titles, e.g. "earbuds", "espresso machine", "travel mug">
    FEATURES: <up to 3 short English features the shopper asked for, as written in shop titles, comma separated, or none>
    Only include features the shopper actually asked for. No prices, no brands unless named, no explanations.
    """

    public static func rawResponse(for text: String, timeout: Duration = .seconds(5)) async -> String? {
        guard #available(macOS 26, *), isAvailable else { return nil }
        return await withTaskGroup(of: String?.self) { group in
            group.addTask { await Model.respond(instructions: instructions, prompt: text) }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    public static func interpret(_ base: SearchQuery, timeout: Duration = .seconds(5)) async -> SearchQuery {
        guard let text = await rawResponse(for: base.raw, timeout: timeout) else { return base }
        if ProcessInfo.processInfo.environment["PF_DEBUG"] != nil { print("[apple] \(text.replacingOccurrences(of: "\n", with: " ⏎ "))") }
        return merge(base, modelOutput: text)
    }

    /// Finds the lexicon concept inside a phrase ("running headphones" → headphones) and the leftover words.
    static func lexiconConcept(in phrase: String, productTypesOnly: Bool) -> (LexiconEntry, rest: [String])? {
        let doc = TextMatch.Doc(phrase)
        for (form, idx) in Lexicon.formIndex where doc.has(form) {
            let e = Lexicon.entries[idx]
            if productTypesOnly && !e.isProductType { continue }
            let formToks = Set(TextMatch.tokens(form).map(TextMatch.stem))
            let rest = doc.tokens.filter { !formToks.contains(TextMatch.stem($0)) && !Lexicon.stopwords.contains($0) }
            return (e, rest)
        }
        return nil
    }

    /// Merges the model's lines into the rule-based query. Public for testing.
    public static func merge(_ base: SearchQuery, modelOutput text: String) -> SearchQuery {
        let lower = text.lowercased()
        // Refusals / chatty answers are not search terms.
        for marker in ["sorry", "cannot", "can't", "i'm ", "i am ", "unable", "as an ai", "please provide"] where lower.contains(marker) {
            return base
        }
        var fields: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "*-#"))).uppercased()
            fields[key] = parts[1].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'<>.")))
        }
        // The small model often skips the labels and answers "Running earbuds, Android compatible":
        // first item = product, the rest = features.
        if fields["PRODUCT"] == nil {
            let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
            let items = firstLine.split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'<>."))) }
            if let p = items.first, !p.isEmpty {
                fields["PRODUCT"] = p
                if fields["FEATURES"] == nil { fields["FEATURES"] = items.dropFirst().joined(separator: ",") }
            }
        }
        func list(_ k: String) -> [String] {
            (fields[k] ?? "").split(separator: ",").map { TextMatch.fold(String($0)) }
                .filter { !$0.isEmpty && $0 != "none" && $0 != "n/a" && $0.count <= 40 }
        }
        guard let product = list("PRODUCT").first, TextMatch.tokens(product).count <= 4 else { return base }

        var q = base
        // The model named the product. The rule parser's leftover free words in a long sentence
        // are mostly noise ("doesn", "fall", "out"): keep only recognized concepts, brands and model numbers.
        // Short queries keep every word the user typed (they are deliberate: brands, names).
        let contentWords = TextMatch.tokens(TextMatch.fold(base.raw)).filter { !Lexicon.stopwords.contains($0) }
        if contentWords.count >= 4 { q.groups.removeAll { g in
            g.forms.count == 1 && g.forms[0].rangeOfCharacter(from: .decimalDigits) == nil
                && !Lexicon.entries.contains(where: { $0.allForms.contains(g.forms[0]) })
                && !g.forms.contains(where: Brands.all.contains)
        } }

        // Any product type the rules guessed becomes a plain attribute.
        for i in q.groups.indices where q.groups[i].isProductType {
            q.groups[i].isProductType = false
            q.groups[i].weight = 1.0
        }

        if let literal = literalProductType(base) {
            // A product the user wrote in so many words stays the product: the model only adds features.
            q.groups.removeAll { $0.forms == literal.forms }
            q.groups.insert(literal, at: 0)
        } else if let (entry, rest) = lexiconConcept(in: product, productTypesOnly: true) {
            q.groups.removeAll { $0.forms == entry.allForms }
            q.groups.insert(TermGroup(display: entry.en[0], forms: entry.allForms, en: entry.en[0], ro: entry.ro[0],
                                      isProductType: true, weight: 3.0), at: 0)
            for w in rest where !q.groups.contains(where: { $0.forms.contains(w) }) {
                if let e = Lexicon.entries.first(where: { $0.allForms.contains(w) && !$0.isProductType }) {
                    q.groups.append(TermGroup(display: w, forms: e.allForms, en: e.en[0], ro: e.ro[0], isProductType: false, weight: 1.0))
                }
            }
        } else if product.rangeOfCharacter(from: .decimalDigits) != nil {
            // "iphone 13 reconditioned" is a model, not a kind of product: no title says it in those words.
            // Use the kind the model name implies (phone, graphics card), when there is one.
            let f = TextMatch.fold(base.raw)
            if let type = Lexicon.typeEvidence.first(where: { $0.value.firstMatch(in: f, range: NSRange(location: 0, length: (f as NSString).length)) != nil })?.key,
               let entry = Lexicon.entries.first(where: { $0.isProductType && $0.en.contains(type) }) {
                q.groups.insert(TermGroup(display: entry.en[0], forms: entry.allForms, en: entry.en[0], ro: entry.ro[0],
                                          isProductType: true, weight: 3.0), at: 0)
            }
        } else {
            // Unknown concept: English only (Amazon), the Romanian stores get the user's own words.
            q.groups.removeAll { $0.forms.contains(product) }
            q.groups.insert(TermGroup(display: product, forms: [product], en: product, ro: TextMatch.fold(base.raw).split(separator: " ").prefix(4).joined(separator: " "),
                                      isProductType: true, weight: 3.0), at: 0)
        }

        for f in list("FEATURES").prefix(3) {
            if TextMatch.tokens(f).contains(where: Lexicon.cheapWords.contains) || f.contains("afford") || f.contains("inexpensive") || f.contains("budget") {
                q.preferCheap = true
                continue
            }
            guard !q.groups.contains(where: { $0.forms.contains(f) }) else { continue }
            if let (e, _) = lexiconConcept(in: f, productTypesOnly: false), !e.isProductType {
                guard !q.groups.contains(where: { $0.forms == e.allForms }) else { continue }
                q.groups.append(TermGroup(display: e.en[0], forms: e.allForms, en: e.en[0], ro: e.ro[0], isProductType: false, weight: 1.0))
            }
            // Unrecognized multi-word features are too unreliable to filter on.
        }

        q.interpretedByAppleModel = true
        QueryParser.buildStoreQueries(&q)
        return q
    }
}

/// Everything that touches FoundationModels, isolated so the app still runs on macOS 14/15.
@available(macOS 26, *)
private enum Model {
    static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    static var availabilityDescription: String {
        switch SystemLanguageModel.default.availability {
        case .available: return "Available"
        case .unavailable(let reason):
            switch reason {
            case .appleIntelligenceNotEnabled: return "Turn on Apple Intelligence in System Settings to use it"
            case .deviceNotEligible: return "Not supported on this Mac"
            case .modelNotReady: return "Model is still downloading"
            @unknown default: return "Unavailable"
            }
        }
    }

    static func respond(instructions: String, prompt: String) async -> String? {
        do {
            let session = LanguageModelSession(instructions: instructions)
            let r = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0))
            return r.content
        } catch { return nil }
    }
}
