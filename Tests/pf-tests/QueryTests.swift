import Foundation
@testable import ProductFinderCore

struct QueryParserTests {
    func romanianBudgetAndTranslation() {
        let q = QueryParser.parse("casti wireless noise cancelling sub 500 lei")
        expect(q.productType?.en == "headphones")
        expect(q.maxPriceRON == 500)
        expect(q.minPriceRON == nil)
        expect(q.storeQueryRO == "casti wireless anc")
        expect(q.storeQueryEN == "headphones wireless anc")
    }

    func englishHeadNounIsLast() {
        let q = QueryParser.parse("laptop backpack waterproof under 300 lei")
        expect(q.productType?.en == "backpack")
        expect(q.storeQueryRO.hasPrefix("rucsac"))
    }

    func forClauseKeepsHead() {
        let q = QueryParser.parse("case for iphone 15")
        expect(q.productType?.en == "case")
    }

    func euroBudgetConverted() {
        let q = QueryParser.parse("mechanical keyboard under €100")
        let max = try! require(q.maxPriceRON)
        expect(max > 450 && max < 560)
    }

    func rangeBudget() {
        let q = QueryParser.parse("monitor intre 500 si 900 lei")
        expect(q.minPriceRON == 500)
        expect(q.maxPriceRON == 900)
    }

    func sizeIsNotAPrice() {
        let q = QueryParser.parse("air fryer 5 l")
        expect(q.maxPriceRON == nil)
        expect(q.groups.contains { $0.display == "5l" })
    }

    func negativesAndWirelessRomanian() {
        let q = QueryParser.parse("aspirator robot fara sac")
        expect(q.negatives.map(\.display) == ["sac"])
        let w = QueryParser.parse("casti fara fir")
        expect(w.negatives.isEmpty)
        expect(w.groups.contains { $0.en == "wireless" })
        let n = QueryParser.parse("noise cancelling headphones")
        expect(n.negatives.isEmpty) // "no" inside "noise" is not a negation
    }

    func cheapFlag() {
        expect(QueryParser.parse("cheap usb-c charger").preferCheap)
    }

    func modelCodeMatching() {
        let d = TextMatch.Doc("Casti Over the Ear Sony WH-1000XM5B, Wireless")
        expect(d.has("wh-1000xm5"))
        expect(!d.has("wh-1000xm4"))
        expect(TextMatch.Doc("Sony WH 1000XM5").has("wh-1000xm5"))
    }

    func diacriticsFolded() {
        expect(TextMatch.fold("Căști Șoc Țânțar") == "casti soc tantar")
        expect(TextMatch.Doc("Tastaturi mecanice").has("tastatura"))
        expect(TextMatch.Doc("Căștile mele").has("casti"))
    }
}

struct AppleMergeTests {
    func unlabeledAnswerIsUnderstood() {
        let base = QueryParser.parse("something for running that doesn't fall out of my ears and works with android")
        let q = AppleQueryInterpreter.merge(base, modelOutput: "Running earbuds, Android compatible")
        expect(q.productType?.en == "headphones")
        expect(q.storeQueryRO.hasPrefix("casti"))
        expect(!q.groups.contains { $0.display == "fall" })
        expect(q.negatives.isEmpty)
    }

    func labeledAnswerAndCheap() {
        let base = QueryParser.parse("i want a quiet machine that makes coffee from beans, nothing too expensive")
        let q = AppleQueryInterpreter.merge(base, modelOutput: "PRODUCT: espresso machine\nFEATURES: quiet, affordable")
        expect(q.productType?.ro == "espressor")
        expect(q.preferCheap)
    }

    func shortQueryKeepsUserWords() {
        let base = QueryParser.parse("xqzv blorptastic gadget")
        let q = AppleQueryInterpreter.merge(base, modelOutput: "gadget")
        expect(q.groups.contains { $0.display == "xqzv" })
        expect(q.groups.contains { $0.display == "blorptastic" })
    }

    func garbageIsIgnored() {
        let base = QueryParser.parse("mechanical keyboard")
        let q = AppleQueryInterpreter.merge(base, modelOutput: "I'm sorry, I cannot help with that request because it is unclear what you mean")
        expect(q == base)
    }
}

extension AppleMergeTests {
    /// "cafea boabe lavazza crema e aroma" was read as "coffee machine" without Lavazza.
    func literalTypeAndBrandsSurvive() {
        let base = QueryParser.parse("cafea boabe lavazza crema e aroma")
        expect(!AppleQueryInterpreter.shouldInterpret(base), "a keyword search doesn't need the model")
        let q = AppleQueryInterpreter.merge(base, modelOutput: "PRODUCT: coffee machine\nFEATURES: crema, aroma")
        expect(q.productType?.en == "coffee beans", "kept the product the user wrote: \(q.productType?.en ?? "nil")")
        expect(q.groups.contains { $0.forms.contains("lavazza") }, "a brand is never dropped as noise")

        let chatty = QueryParser.parse("i need a quiet coffee machine for the office that is not too expensive")
        expect(AppleQueryInterpreter.shouldInterpret(chatty), "a conversational description goes to the model")
        let c = AppleQueryInterpreter.merge(chatty, modelOutput: "PRODUCT: espresso machine\nFEATURES: quiet, affordable")
        expect(c.productType?.en == "coffee machine" && c.preferCheap, "\(c.productType?.en ?? "nil")")
    }
}
