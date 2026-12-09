import Foundation

/// Well-known brands, used to fix typos before the shops are searched ("carhart" → "carhartt",
/// "samsumg" → "samsung"): most shops' own search finds nothing for a misspelled brand.
enum Brands {
    static let all: Set<String> = [
        // Fashion & sport
        "carhartt", "adidas", "puma", "reebok", "converse", "vans", "timberland", "columbia", "patagonia",
        "salomon", "merrell", "asics", "mizuno", "brooks", "hoka", "saucony", "skechers", "levis", "wrangler",
        "tommy", "hilfiger", "calvin", "klein", "guess", "lacoste", "ralph", "lauren", "boss", "armani", "diesel",
        "zara", "mango", "bershka", "stradivarius", "reserved", "superdry", "napapijri", "eastpak", "herschel",
        "fjallraven", "kanken", "samsonite", "delsey", "fossil", "casio", "seiko", "citizen", "tissot",
        "swatch", "garmin", "polar", "suunto", "rayban", "ray-ban", "oakley", "michael", "kors", "furla",
        "decathlon", "quechua", "kipsta", "jordan", "newbalance", "underarmour", "champion", "ellesse",
        "fila", "kappa", "umbro", "lotto", "hummel", "jack", "jones", "vagabond", "birkenstock", "crocs",
        "ugg", "dr", "martens", "clarks", "ecco", "geox", "rieker", "pandora", "swarovski",
        // Electronics
        "samsung", "apple", "iphone", "huawei", "xiaomi", "redmi", "oneplus", "motorola", "nokia", "google",
        "pixel", "sony", "philips", "panasonic", "toshiba", "lenovo", "asus", "acer", "dell", "lenovo",
        "logitech", "razer", "corsair", "steelseries", "hyperx", "jabra", "sennheiser", "beyerdynamic",
        "audio-technica", "marshall", "harman", "kardon", "bose", "anker", "baseus", "ugreen", "belkin",
        "netgear", "tp-link", "tplink", "mikrotik", "ubiquiti", "synology", "western", "seagate", "kingston",
        "crucial", "sandisk", "nvidia", "gigabyte", "msi", "intel", "amd", "canon", "nikon", "fujifilm",
        "olympus", "gopro", "insta360", "dji", "kindle", "kobo", "pocketbook", "nintendo", "playstation",
        "xbox", "microsoft", "sonos", "garmin", "fitbit", "amazfit", "realme", "honor", "oppo", "vivo",
        "nothing", "tcl", "hisense", "vizio", "benq", "viewsonic", "epson", "brother", "lexmark",
        // Home & appliances
        "delonghi", "de'longhi", "krups", "nespresso", "dolce", "gusto", "tefal", "rowenta", "moulinex",
        "bosch", "siemens", "miele", "electrolux", "whirlpool", "beko", "arctic", "gorenje", "indesit",
        "candy", "hotpoint", "zanussi", "dyson", "roborock", "ecovacs", "irobot", "roomba", "dreame",
        "karcher", "vileda", "russell", "hobbs", "braun", "oral-b", "remington", "babyliss", "ninja",
        "cosori", "instant", "kenwood", "kitchenaid", "smeg", "sage", "breville", "gaggia", "jura",
        "melitta", "bialetti", "hario", "chemex", "aeropress", "fellow", "comandante", "timemore", "baratza",
        "lavazza", "illy", "segafredo", "tchibo", "jacobs", "doncafe", "starbucks", "zepter", "fissler",
        "zwilling", "victorinox", "wusthof", "ikea", "stanley", "contigo", "thermos", "yeti", "hydro",
        "nalgene", "lego", "playmobil", "hasbro", "mattel", "barbie", "chicco", "cybex", "britax",
        // Tools & garden & car
        "makita", "dewalt", "milwaukee", "metabo", "einhell", "ryobi", "hitachi", "hikoki", "stihl", "husqvarna",
        "gardena", "parkside", "worx", "black+decker", "stanley", "michelin", "continental", "pirelli",
        "bridgestone", "goodyear", "hankook", "nokian", "castrol", "mobil", "shell", "liqui", "moly",
        // Beauty & pets
        "loreal", "l'oreal", "nivea", "garnier", "dove", "cerave", "la", "roche", "posay", "vichy", "avene",
        "bioderma", "clinique", "lancome", "dior", "chanel", "gucci", "versace", "hugo", "paco", "rabanne",
        "yves", "saint", "laurent", "royal", "canin", "purina", "whiskas", "pedigree", "brit", "acana", "orijen",
    ]

    /// Brands that are one letter away from an ordinary word ("columbia"/"colombia", "gardena"/"garden",
    /// "salomon"/"salmon"): never used as a correction.
    static let neverCorrectTo: Set<String> = [
        "columbia", "salomon", "reserved", "instant", "nothing", "champion", "brother", "western", "fellow",
        "dreame", "gardena", "gigabyte", "crucial", "diesel", "marshall", "harman", "citizen", "pedigree",
        "vagabond", "clarks", "brooks", "jacobs", "realme", "corsair", "thermos", "decathlon",
    ]

    /// The brand a word was probably meant to be, or nil. Only brands of 6+ letters, one edit away,
    /// starting with the same letter, and only when exactly one brand fits.
    static func correction(for word: String) -> String? {
        guard word.count >= 5, !all.contains(word), word.rangeOfCharacter(from: .decimalDigits) == nil else { return nil }
        let w = Array(word)
        var best: String?
        for b in all where abs(b.count - w.count) <= 1 && b.first == w.first && b.count >= 6 && !neverCorrectTo.contains(b) {
            if editDistanceAtMostOne(w, Array(b)) {
                if best != nil { return nil }          // ambiguous: two brands fit, guess neither
                best = b
            }
        }
        return best
    }

    /// Levenshtein distance ≤ 1, or one swap of neighbouring letters ("samsnug").
    static func editDistanceAtMostOne(_ a: [Character], _ b: [Character]) -> Bool {
        if a == b { return true }
        if a.count == b.count {
            let diffs = a.indices.filter { a[$0] != b[$0] }
            if diffs.count == 1 { return true }
            if diffs.count == 2, diffs[1] == diffs[0] + 1, a[diffs[0]] == b[diffs[1]], a[diffs[1]] == b[diffs[0]] { return true }
            return false
        }
        let (s, l) = a.count < b.count ? (a, b) : (b, a)
        guard l.count - s.count == 1 else { return false }
        var i = 0, j = 0, skipped = false
        while i < s.count && j < l.count {
            if s[i] == l[j] { i += 1; j += 1 }
            else if skipped { return false }
            else { skipped = true; j += 1 }
        }
        return true
    }
}
