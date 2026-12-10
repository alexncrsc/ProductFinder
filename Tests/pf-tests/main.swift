import Foundation

// Minimal test harness: Swift Testing / XCTest need Xcode to run, this needs only the Command Line Tools.
nonisolated(unsafe) var failures: [String] = []
nonisolated(unsafe) var checks = 0

struct RequireError: Error {}

func expect(_ condition: @autoclosure () -> Bool, _ note: @autoclosure () -> String = "", file: String = #fileID, line: Int = #line) {
    checks += 1
    if !condition() { let n = note(); failures.append("\(file):\(line)" + (n.isEmpty ? "" : " (\(n))")) }
}

func require<T>(_ value: T?, file: String = #fileID, line: Int = #line) throws -> T {
    checks += 1
    guard let value else { failures.append("\(file):\(line) (required value was nil)"); throw RequireError() }
    return value
}

func run(_ name: String, _ body: () throws -> Void) {
    let before = failures.count
    do { try body() } catch { failures.append("\(name): threw \(error)") }
    print(failures.count == before ? "  ✓ \(name)" : "  ✗ \(name)  ← \(failures[before...].joined(separator: ", "))")
}

func runAsync(_ name: String, _ body: () async throws -> Void) async {
    let before = failures.count
    do { try await body() } catch { failures.append("\(name): threw \(error)") }
    print(failures.count == before ? "  ✓ \(name)" : "  ✗ \(name)  ← \(failures[before...].joined(separator: ", "))")
}

print("Store parsers")
let sp = StoreParserTests()
run("eMAG parses cards", sp.emagParsesCards)
run("CEL parses cards", sp.celParsesCards)
run("Amazon parses + flags sponsored", sp.amazonParsesAndFlagsSponsored)
run("challenge detection", sp.challengeDetection)
run("price parsing", sp.priceParsing)

print("Query parser")
let qp = QueryParserTests()
run("Romanian budget + translation", qp.romanianBudgetAndTranslation)
run("English head noun is last", qp.englishHeadNounIsLast)
run("'for' clause keeps head", qp.forClauseKeepsHead)
run("euro budget converted", qp.euroBudgetConverted)
run("range budget", qp.rangeBudget)
run("size is not a price", qp.sizeIsNotAPrice)
run("negatives + 'fara fir'", qp.negativesAndWirelessRomanian)
run("cheap flag", qp.cheapFlag)
run("model code matching", qp.modelCodeMatching)
run("diacritics folded", qp.diacriticsFolded)

print("Apple model merge")
let am = AppleMergeTests()
run("unlabeled answer understood", am.unlabeledAnswerIsUnderstood)
run("labeled answer + cheap", am.labeledAnswerAndCheap)
run("garbage ignored", am.garbageIsIgnored)
run("short query keeps user words", am.shortQueryKeepsUserWords)
run("a product type and brand the user typed survive the model", am.literalTypeAndBrandsSurvive)

print("Ranker")
let rk = RankerTests()
run("sponsored / out of stock never shown", rk.sponsoredAndOutOfStockNeverShown)
run("budget respected", rk.budgetIsRespected)
run("many good reviews beat few perfect", rk.manyGoodReviewsBeatFewPerfectOnes)
run("accessories demoted", rk.accessoriesAreDemoted)
run("irrelevant items dropped", rk.irrelevantItemsDropped)
run("duplicates across stores merged", rk.duplicatesAcrossStoresMerged)
run("named model is mandatory", rk.namedModelIsMandatory)
run("negative terms excluded", rk.negativeTermsExcluded)
run("nonsense words give no results", rk.nonsenseWordsGiveNoResults)

print("Any-shop reader & web search")
run("JSON-LD shop page (real)", WebTests.jsonLDShop)
run("product-grid shop pages (real)", WebTests.gridShop)
run("JSON-LD edge cases", WebTests.jsonLDEdgeCases)
run("grid edge cases (sale price, ads, banners, foreign links)", WebTests.gridEdgeCases)
run("price formats", WebTests.priceParsing)
run("Auchan API", WebTests.auchan)
run("DuckDuckGo organic results", WebTests.duckDuckGo)
run("Bing organic results", WebTests.bing)
run("choosing shops to visit", WebTests.pickShops)
run("finding a shop's own search", WebTests.shopSearchURL)
run("region of web shops", WebTests.regionOfWebShops)
run("loose phrase matching", MatchRegressionTests.loosePhrase)
run("a different product type is never shown", MatchRegressionTests.wrongProductTypeExcluded)
run("drip coffee bags are not empty filter bags", MatchRegressionTests.dripBagsNotFilters)
run("every word of a short search must match", MatchRegressionTests.everyWordMustMatch)
run("misspelled brands are corrected, real words are not", MatchRegressionTests.brandTypos)
run("lexicon has no duplicate forms; RO and EN agree", MatchRegressionTests.lexiconIsConsistent)

print("Compare, list, find it cheaper (1.2)")
run("one product in several shops becomes one card with every price", CompareTests.sameProductBecomesOffers)
run("different sizes and far-off prices stay separate products", CompareTests.differentProductsStayApart)
run("a shared barcode means the same product", CompareTests.barcodeDecides)
run("the pasted link's own listing is always in the comparison", CompareTests.pastedLinkOfferIsKept)
run("search words from a link say the package size once", CompareTests.linkQueryKeepsSizeOnce)
run("a category page is not a product page", CompareTests.categoryPageIsNotAProduct)
run("link errors are explained in words", CompareTests.linkErrorsInWords)
run("sort by price, price per kg and rating; filter by shop, country, price, ratings", CompareTests.sortAndFilter)
run("price per kg / litre from the package size", CompareTests.unitPrices)
run("product links are told apart from search words", CompareTests.recognisesLinks)
run("search words for a product from its title", CompareTests.searchWordsFromTitle)
run("product pages: eMAG JSON-LD, Magento meta tags, Amazon, related products", CompareTests.readsProductPages)
run("the linked product comes first", CompareTests.linkedProductComesFirst)

print("Accuracy (1.1)")
run("lei at today's BNR rate, saved for offline use", AccuracyTests.exchangeRates)
run("iPhone 15 is not iPhone 15 Pro; Galaxy S24 is not S24 Ultra", AccuracyTests.modelVariants)
run("128 GB and 256 GB are different products", AccuracyTests.differentSpecsNotMerged)
run("AirPods Pro 2, Pixel 8 (not 8a), MacBook Air, refurbished phones, RTX 4060 (live-run fixes)", AccuracyTests.liveRunFixes)
run("the same link twice is shown once, with its price", AccuracyTests.sameLinkShownOnce)
run("listings without price or picture come after complete ones; sources capped at 8 s", AccuracyTests.incompleteListingsLast)
run("a captcha page is a blocked shop, never results (CEL.ro)", AccuracyTests.captchaIsBlocked)
run("price-history and comparison sites are never read as shops", AccuracyTests.comparatorsAreNotShops)
run("a bare device name means the device, not its cases", AccuracyTests.bareDeviceNameMeansDevice)
run("Apple's model: a model name is not a product type", AccuracyTests.modelNameIsNotAType)
run("brands send a search to the specialist shops that sell them", AccuracyTests.brandsRouteSpecialistShops)
run("a category page is not a product", AccuracyTests.categoryPageIsNotAProduct)
run("instalments, savings and Tailwind 'font-bold' don't fool the price", AccuracyTests.gridPricesReadRight)
run("Carrefour, ITGalaxy, Noriel and Dedeman pages are read", NewShopTests.readsEachShop)
run("specialist shops are asked only about what they sell", NewShopTests.specialistShopsAskedOnlyAboutWhatTheySell)
await runAsync("a shop that doesn't sell it is not asked and not shown", NewShopTests.skippedShopsAreHiddenAndNotAsked)
await runAsync("web shops appear one by one while the round runs", NewShopTests.webRoundStreams)

print("Search engine resilience")
await runAsync("fast stores are shown before the web round ends", PartialTests.fastStoresShowFirst)
await runAsync("one store failing / hanging does not break the search", EngineTests.failingAndSlowStores)
await runAsync("blocked store is skipped for a while", EngineTests.blockedStoreCoolsDown)

print("\n\(checks) checks, \(failures.count) failed")
exit(failures.isEmpty ? 0 : 1)
