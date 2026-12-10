import Foundation
import ProductFinderCore

// Usage: pf [--no-apple] [--only eMAG,Amazon] [--all] "your product description"
var args = Array(CommandLine.arguments.dropFirst())
/// --require "carhartt ; ghiozdan/backpack/rucsac": every result title must contain one alternative of each part.
var required = ""
// Developer helper: pf --fetch URL OUTFILE  (saves a page fetched exactly like the app does)
if args.first == "--fetch", args.count == 3, let u = URL(string: args[1]) {
    do {
        let html = try await HTTPClient.shared.html(u, acceptLanguage: "en-US,en;q=0.9")
        try html.write(toFile: args[2], atomically: true, encoding: .utf8)
        print("saved \(html.count) chars")
    } catch { print("error: \(error)") }
    exit(0)
}
// Developer helper: pf --parse FILE URL  (reads products from a saved page of any shop)
if args.first == "--parse", args.count == 3, let u = URL(string: args[2]),
   let html = try? String(contentsOfFile: args[1], encoding: .utf8) {
    let items = GenericShopParser.parse(html, pageURL: u)
    print("\(items.count) products")
    for it in items { print("  \(it.isSponsored ? "[AD] " : "")\(it.inStock ? "" : "[OOS] ")\(it.title.prefix(80)) | \(it.formattedPrice ?? "-") | \(it.rating.map { String($0) } ?? "-")★ | \(it.url.absoluteString.prefix(70)) | img:\(it.imageURL != nil)") }
    exit(0)
}
// Developer helper: pf --page FILE URL  (reads the one product on a saved product page)
if args.first == "--page", args.count == 3, let u = URL(string: args[2]),
   let html = try? String(contentsOfFile: args[1], encoding: .utf8) {
    if let p = GenericShopParser.pageProduct(html, pageURL: u) {
        print("\(p.title) | \(p.formattedPrice ?? "no price") | gtin \(p.gtin ?? "-") mpn \(p.mpn ?? "-") | img:\(p.imageURL != nil) | stock:\(p.inStock)")
        print("query: \(LinkLookup.query(for: p.title))")
    } else { print("no product") }
    exit(0)
}
var useApple = true
var showAll = false
var rawMode = false
var checkMode = false
var expectNone = false
var forbidden = ""
var timingMode = false
var cheaperLink: String?
var sources = Set(SearchEngine.allSourceNames)
var queryWords: [String] = []
while !args.isEmpty {
    let a = args.removeFirst()
    switch a {
    case "--no-apple": useApple = false
    case "--all": showAll = true
    case "--raw": rawMode = true
    case "--check": checkMode = true
    case "--expect-none": expectNone = true
    case "--require": if !args.isEmpty { required = args.removeFirst() }
    case "--forbid": if !args.isEmpty { forbidden = args.removeFirst() }
    case "--timing": timingMode = true
    case "--cheaper": if !args.isEmpty { cheaperLink = args.removeFirst() }
    case "--only": if !args.isEmpty { sources = Set(args.removeFirst().split(separator: ",").map(String.init)) }
    default: queryWords.append(a)
    }
}
var raw = queryWords.joined(separator: " ")
// pf --cheaper URL: read the product on that page, then search it in every shop.
var linked: Product?
if let link = cheaperLink {
    guard let url = LinkLookup.productURL(in: link) else { print("not a link: \(link)"); exit(2) }
    await ExchangeRates.shared.refresh()
    do {
        let found = try await LinkLookup.find(url)
        linked = found.product
        raw = found.query
        print("Link       : \(found.product.store) · \(found.product.formattedPrice ?? "no price") · \(found.product.title)")
        print("Codes      : gtin \(found.product.gtin ?? "-")  mpn \(found.product.mpn ?? "-")")
    } catch {
        print("Link error : \(LinkLookup.message(for: error, url: url))")
        exit(1)
    }
}
guard !raw.isEmpty else {
    print("usage: pf [--no-apple] [--only \(SearchEngine.allSourceNames.joined(separator: ","))] [--all] [--raw] \"product description\"")
    print("       pf --cheaper <product link>")
    exit(2)
}

await ExchangeRates.shared.refresh()
let parsed = QueryParser.parse(raw)
print("Query      : \(raw)")
print("Type       : \(parsed.productType?.display ?? "-")   terms: \(parsed.groups.map(\.display).joined(separator: " | "))")
if !parsed.negatives.isEmpty { print("Exclude    : \(parsed.negatives.map(\.display).joined(separator: ", "))") }
if let b = parsed.budgetLabel { print("Budget     : \(b)  (RON \(parsed.minPriceRON.map { String(Int($0)) } ?? "-")…\(parsed.maxPriceRON.map { String(Int($0)) } ?? "-"))") }
print("Apple model: \(AppleQueryInterpreter.availabilityDescription)")
print("Rates      : EUR \(ExchangeRates.shared.rate("EUR") ?? 0) lei (BNR \(ExchangeRates.shared.publishedDate ?? "built-in"))")

if rawMode {
    for p in SearchEngine.defaultProviders where sources.contains(p.name) {
        if !p.isRelevant(parsed) { print("== \(p.name): not asked (doesn't sell this)"); continue }
        do {
            let items = try await p.search(parsed)
            print("== \(p.name): \(items.count)")
            for it in items { print("  \(it.isSponsored ? "[AD] " : "")\(it.inStock ? "" : "[OOS] ")\(it.title.prefix(90)) | \(it.formattedPrice ?? "-") | \(it.rating.map { String($0) } ?? "-")★ \(it.reviewCount ?? 0)" + (showAll ? " | " + it.url.absoluteString : "")) }
        } catch { print("== \(p.name): ERROR \(error)") }
    }
    exit(0)
}

/// Time until the first results were shown (partial results while slower shops still search).
final class FirstResult: @unchecked Sendable {
    private let lock = NSLock()
    private var t: Double?
    let start = Date()
    func mark() { lock.lock(); if t == nil { t = Date().timeIntervalSince(start) }; lock.unlock() }
    var seconds: Double? { lock.lock(); defer { lock.unlock() }; return t }
}

let engine = SearchEngine()
let t0 = Date()
if checkMode || timingMode {
    // Usage test: run a real search and verify the app's promises on every result.
    let first = FirstResult()
    let r = await engine.search(raw, options: .init(enabledSources: sources, useAppleModel: useApple, maxResults: 10)) { partial in
        if !partial.products.isEmpty { first.mark() }
    }
    let secs = Date().timeIntervalSince(t0)
    let firstSecs = first.seconds ?? (r.products.isEmpty ? secs : secs)
    if timingMode && !checkMode {
        print(String(format: "first %.1fs  final %.1fs  %d results  %@", firstSecs, secs, r.products.count, raw))
        exit(0)
    }
    var problems: [String] = []
    let okSources = r.sources.filter { $0.state.isSuccess }.count
    if okSources < min(2, sources.count) { problems.append("only \(okSources) source(s) answered: " + r.sources.map { "\($0.name)=\($0.state)" }.joined(separator: ",")) }
    if expectNone {
        if !r.products.isEmpty { problems.append("expected no results, got \(r.products.count): \(r.products[0].product.title.prefix(50))") }
    } else if r.products.reduce(0, { $0 + max(1, $1.offers.count) }) < 3 {
        // One exact model sold by three shops is one card with three prices: count the offers.
        problems.append("only \(r.products.count) results")
    }
    if Set(r.products.map { $0.product.url }).count != r.products.count { problems.append("duplicate links") }
    for x in r.products {
        let p = x.product
        if p.isSponsored { problems.append("sponsored item shown: \(p.title.prefix(40))") }
        if !p.inStock { problems.append("out-of-stock item shown: \(p.title.prefix(40))") }
        if p.url.scheme != "https" || p.url.host == nil { problems.append("bad link \(p.url)") }
        if p.title.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("empty title") }
        if let max = r.query.maxPriceRON, let price = p.price {
            let ron = Currency.toRON(price, p.currency) ?? price
            if ron > max * 1.16 { problems.append("over budget: \(p.formattedPrice ?? "") \(p.title.prefix(30))") }
        }
        if let min = r.query.minPriceRON, let price = p.price, (Currency.toRON(price, p.currency) ?? price) < min * 0.85 {
            problems.append("under minimum: \(p.formattedPrice ?? "")")
        }
        if let t = r.query.productType, !x.matchedTerms.contains(t.display) { problems.append("type '\(t.display)' not matched: \(p.title.prefix(50))") }
        let titleDoc = TextMatch.Doc(p.title + " " + (p.category ?? ""))
        // "a/b ; c ; !d": every result has a or b, and c, and never d.
        let parts = required.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        for part in parts where !part.hasPrefix("!") {
            let alts = part.split(separator: "/").map { TextMatch.fold($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
            if !alts.isEmpty && !alts.contains(where: titleDoc.has) { problems.append("missing '\(alts.joined(separator: "/"))': \(p.title.prefix(60))") }
        }
        let banned = parts.filter { $0.hasPrefix("!") }.map { String($0.dropFirst()) }
            + forbidden.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        // A banned phrase must appear as written ("s24 ultra"), not as words far apart ("S24 … ultra slim").
        let titleWords = " " + TextMatch.tokens(TextMatch.fold(p.title)).joined(separator: " ") + " "
        func bannedHit(_ w: String) -> Bool {
            w.contains(" ") ? titleWords.contains(" " + TextMatch.tokens(w).joined(separator: " ") + " ") : TextMatch.Doc(p.title).has(w)
        }
        for word in banned.map(TextMatch.fold) where !word.isEmpty && bannedHit(word) {
            problems.append("has '\(word)': \(p.title.prefix(60))")
        }
        for n in r.query.negatives where TextMatch.Doc(p.title).has(n.forms[0]) { problems.append("excluded word '\(n.display)' present: \(p.title.prefix(40))") }
    }
    let stores = Set(r.products.map { $0.product.store })
    let line = String(format: "%5.1fs (first %4.1fs) %2d results %d stores", secs, firstSecs, r.products.count, stores.count)
    if problems.isEmpty { print("✓ \(line)  \(raw)") }
    else { print("✗ \(line)  \(raw)"); for p in problems.prefix(6) { print("     - \(p)") } }
    exit(problems.isEmpty ? 0 : 1)
}
var searchOptions = SearchEngine.Options(enabledSources: sources, useAppleModel: useApple, maxResults: showAll ? 30 : 10)
if let linked { searchOptions.include = [linked] }
var result = await engine.search(raw, options: searchOptions)
if let linked { result = LinkLookup.focus(result, on: linked.url) }
if result.usedAppleModel {
    print("Interpreted: \(result.query.groups.map(\.display).joined(separator: " | "))  excl: \(result.query.negatives.map(\.display).joined(separator: ", "))")
}
print("Store query: RO=\"\(result.query.storeQueryRO)\"  EN=\"\(result.query.storeQueryEN)\"")
print(String(format: "Time       : %.1fs   sponsored removed: %d", Date().timeIntervalSince(t0), result.sponsoredRemoved))
for s in result.sources {
    let st: String
    switch s.state {
    case .ok(let n): st = "✓ \(n) items"
    case .empty: st = "✓ no items"
    case .blocked: st = "⚠ blocked"
    case .failed(let m): st = "✗ \(m)"
    case .disabled: st = "– off"
    case .skipped: st = "– not asked"
    case .loading: st = "… loading"
    }
    print("  \(s.name.padding(toLength: 9, withPad: " ", startingAt: 0)) \(st)  (\(s.millis) ms)")
}
print("")
if result.products.isEmpty { print("No good matches.") }
for (i, r) in result.products.enumerated() {
    let p = r.product
    print(String(format: "%2d. [%.2f rel %.2f q %.2f] %@", i + 1, r.score, r.relevance, r.quality, p.title))
    print("    \(p.store) · \(p.formattedPrice ?? "no price") · \(r.reasons.joined(separator: " · "))")
    if r.offers.count > 1 {
        print("    offers: " + r.offers.map { o in
            "\(o.store) \(o.formattedPrice ?? "?")" + (linked.map { LinkLookup.sameLink(o.url, $0.url) } == true ? " (your link)" : "")
        }.joined(separator: " | ")
              + (r.cheaper.map { "   ← cheapest at \($0.store)" } ?? ""))
        if showAll { for o in r.offers { print("      \(o.store): \(o.url.absoluteString)") } }
    }
    print("    \(p.url.absoluteString)")
    print("    img: \(p.imageURL?.absoluteString ?? "NONE")")
}
