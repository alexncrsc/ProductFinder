import Foundation
import SwiftSoup

public protocol ProductProvider: Sendable {
    var name: String { get }
    /// "RO" or "INTL"
    var region: String { get }
    func search(_ query: SearchQuery) async throws -> [Product]
    /// False when the shop doesn't sell this kind of product (a toy shop asked about laptops): it is not asked.
    func isRelevant(_ query: SearchQuery) -> Bool
    /// Like `search`, also handing over what was found so far while a slow source is still working.
    func search(_ query: SearchQuery, progress: @escaping @Sendable ([Product]) async -> Void) async throws -> [Product]
}

extension ProductProvider {
    public func isRelevant(_ query: SearchQuery) -> Bool { true }

    public func search(_ query: SearchQuery, progress: @escaping @Sendable ([Product]) async -> Void) async throws -> [Product] {
        try await search(query)
    }
}

/// Parsing helpers shared by providers.
enum ParseUtil {
    /// "1.234,56" / "1,234.56" / "322.41" / "30,29" → Double
    static func price(_ raw: String) -> Double? {
        var s = raw.replacingOccurrences(of: #"[^\d.,]"#, with: "", options: .regularExpression)
        guard !s.isEmpty else { return nil }
        let lastDot = s.lastIndex(of: "."), lastComma = s.lastIndex(of: ",")
        if let d = lastDot, let c = lastComma {
            // the later separator is the decimal one
            if d > c { s = s.replacingOccurrences(of: ",", with: "") }
            else { s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        } else if let c = lastComma {
            let decimals = s.distance(from: c, to: s.endIndex) - 1
            s = decimals == 3 ? s.replacingOccurrences(of: ",", with: "") : s.replacingOccurrences(of: ",", with: ".")
        } else if let d = lastDot {
            let decimals = s.distance(from: d, to: s.endIndex) - 1
            if decimals == 3 && s.filter({ $0 == "." }).count >= 1 && s.count > 4 { s = s.replacingOccurrences(of: ".", with: "") }
        }
        return Double(s)
    }

    /// "(2,181)" / "9 review-uri" / "17,118 ratings" / "1.2K" → Int
    static func count(_ raw: String) -> Int? {
        let t = raw.lowercased()
        if let m = t.range(of: #"(\d+(?:[.,]\d+)?)\s*k"#, options: .regularExpression) {
            let n = t[m].replacingOccurrences(of: "k", with: "").replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
            if let v = Double(n) { return Int(v * 1000) }
        }
        let digits = t.replacingOccurrences(of: #"[^\d]"#, with: "", options: .regularExpression)
        return Int(digits)
    }

    static func firstNumber(_ raw: String) -> Double? {
        guard let r = raw.range(of: #"\d+(?:[.,]\d+)?"#, options: .regularExpression) else { return nil }
        return Double(raw[r].replacingOccurrences(of: ",", with: "."))
    }

    static func absoluteURL(_ s: String, base: String) -> URL? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.hasPrefix("data:"), !t.hasPrefix("javascript:") else { return nil }
        if t.hasPrefix("//") { return URL(string: "https:" + t) }
        if t.hasPrefix("http") { return URL(string: t.replacingOccurrences(of: "http://", with: "https://")) }
        return URL(string: t, relativeTo: URL(string: base))?.absoluteURL
    }

    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True when an element (card) carries ad/sponsored markers in its classes, attributes or visible labels.
    static func looksSponsored(_ el: Element) -> Bool {
        let cls = ((try? el.className()) ?? "").lowercased()
        if cls.contains("sponsor") || cls.contains("adholder") || cls.contains("promoted") || cls.contains("advert") { return true }
        if let attrs = el.getAttributes() {
            for a in attrs {
                let k = a.getKey().lowercased()
                let v = a.getValue().lowercased()
                if k.contains("sponsor") && v != "false" && v != "0" { return true }
                if (k == "data-ad" || k == "data-is-ad" || k == "data-ads") && v != "false" && v != "0" { return true }
            }
        }
        let labels = (try? el.select("[class*=sponsor], [class*=Sponsor], [aria-label*=Sponsor], [data-component-type=sp-sponsored-result], .s-label-popover-default, [class*=badge-promoted], [class*=card-sponsored], [class*=label-sponsored]")) ?? Elements()
        if !labels.isEmpty() { return true }
        let text = ((try? el.text()) ?? "").lowercased()
        let markers = ["sponsorizat", "promovat", "sponsored", "gesponsert", "publicitate"]
        // Only short label-like matches count: look for the marker as a standalone word.
        for m in markers where text.range(of: "\\b" + m + "\\b", options: .regularExpression) != nil { return true }
        return false
    }

    /// A page with no product cards that looks like an anti-bot challenge.
    /// A captcha or bot-check gate, even when the page around it shows some (unrelated) products:
    /// CEL.ro answers every search with its captcha and a sidebar of the same 34 items.
    static func isCaptchaGate(_ html: String) -> Bool {
        let l = html.prefix(300_000).lowercased()
        // Not "challenge-platform" alone: Cloudflare adds a /challenge-platform/scripts/jsd/ script to normal pages.
        return l.contains("celcaptcha") || l.contains("data-callback=\"oncaptchaok\"") || l.contains("_cf_chl_opt")
            || l.contains("<title>just a moment") || l.contains("validatecaptcha") || l.contains("captcha-delivery")
    }

    static func looksLikeChallenge(_ html: String) -> Bool {
        let l = html.prefix(150_000).lowercased()
        return l.contains("cf-chl") || l.contains("challenge-platform") || l.contains("are you a robot")
            || l.contains("robot check") || l.contains("validatecaptcha") || l.contains("verify you are human")
            || l.contains("access denied") || html.count < 4000
    }
}
