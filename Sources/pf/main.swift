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
var useApple = true
var showAll = false
var rawMode = false
var checkMode = false
var expectNone = false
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
    case "--only": if !args.isEmpty { sources = Set(args.removeFirst().split(separator: ",").map(String.init)) }
    default: queryWords.append(a)
    }
}
let raw = queryWords.joined(separator: " ")
guard !raw.isEmpty else {
    print("usage: pf [--no-apple] [--only Web,eMAG,CEL.ro,Auchan,Amazon] [--all] [--raw] \"product description\"")
    exit(2)
}

let parsed = QueryParser.parse(raw)
print("Query      : \(raw)")
print("Type       : \(parsed.productType?.display ?? "-")   terms: \(parsed.groups.map(\.display).joined(separator: " | "))")
if !parsed.negatives.isEmpty { print("Exclude    : \(parsed.negatives.map(\.display).joined(separator: ", "))") }
if let b = parsed.budgetLabel { print("Budget     : \(b)  (RON \(parsed.minPriceRON.map { String(Int($0)) } ?? "-")…\(parsed.maxPriceRON.map { String(Int($0)) } ?? "-"))") }
print("Apple model: \(AppleQueryInterpreter.availabilityDescription)")

if rawMode {
    let providers: [any ProductProvider] = [WebShopsProvider(), EmagProvider(), CelProvider(), AuchanProvider(), AmazonProvider()]
    for p in providers where sources.contains(p.name) {
        do {
            let items = try await p.search(parsed)
            print("== \(p.name): \(items.count)")
            for it in items { print("  \(it.isSponsored ? "[AD] " : "")\(it.inStock ? "" : "[OOS] ")\(it.title.prefix(90)) | \(it.formattedPrice ?? "-") | \(it.rating.map { String($0) } ?? "-")★ \(it.reviewCount ?? 0)") }
        } catch { print("== \(p.name): ERROR \(error)") }
    }
    exit(0)
}

let engine = SearchEngine()
let t0 = Date()
if checkMode {
    // Usage test: run a real search and verify the app's promises on every result.
    let r = await engine.search(raw, options: .init(enabledSources: sources, useAppleModel: useApple, maxResults: 10))
    let secs = Date().timeIntervalSince(t0)
    var problems: [String] = []
    let okSources = r.sources.filter { $0.state.isSuccess }.count
    if okSources < min(2, sources.count) { problems.append("only \(okSources) source(s) answered: " + r.sources.map { "\($0.name)=\($0.state)" }.joined(separator: ",")) }
    if expectNone {
        if !r.products.isEmpty { problems.append("expected no results, got \(r.products.count): \(r.products[0].product.title.prefix(50))") }
    } else if r.products.count < 3 { problems.append("only \(r.products.count) results") }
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
        for part in required.split(separator: ";") {
            let alts = part.split(separator: "/").map { TextMatch.fold($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
            if !alts.isEmpty && !alts.contains(where: titleDoc.has) { problems.append("missing '\(alts.joined(separator: "/"))': \(p.title.prefix(60))") }
        }
        for n in r.query.negatives where TextMatch.Doc(p.title).has(n.forms[0]) { problems.append("excluded word '\(n.display)' present: \(p.title.prefix(40))") }
    }
    let stores = Set(r.products.map { $0.product.store })
    let line = String(format: "%5.1fs %2d results %d stores", secs, r.products.count, stores.count)
    if problems.isEmpty { print("✓ \(line)  \(raw)") }
    else { print("✗ \(line)  \(raw)"); for p in problems.prefix(6) { print("     - \(p)") } }
    exit(problems.isEmpty ? 0 : 1)
}
let result = await engine.search(raw, options: .init(enabledSources: sources, useAppleModel: useApple, maxResults: showAll ? 30 : 10))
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
    case .loading: st = "… loading"
    }
    print("  \(s.name.padding(toLength: 8, withPad: " ", startingAt: 0)) \(st)  (\(s.millis) ms)")
}
print("")
if result.products.isEmpty { print("No good matches.") }
for (i, r) in result.products.enumerated() {
    let p = r.product
    print(String(format: "%2d. [%.2f rel %.2f q %.2f] %@", i + 1, r.score, r.relevance, r.quality, p.title))
    print("    \(p.store) · \(p.formattedPrice ?? "no price") · \(r.reasons.joined(separator: " · "))\(r.alsoAt.isEmpty ? "" : " · also at " + r.alsoAt.joined(separator: ", "))")
    print("    \(p.url.absoluteString)")
    print("    img: \(p.imageURL?.absoluteString ?? "NONE")")
}
