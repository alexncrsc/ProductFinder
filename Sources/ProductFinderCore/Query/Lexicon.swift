import Foundation

/// A concept with its English and Romanian surface forms.
/// Used to (1) translate the query per store and (2) match product titles in either language.
struct LexiconEntry: Sendable {
    let en: [String]          // first = preferred search form
    let ro: [String]          // first = preferred search form
    let isProductType: Bool

    var allForms: [String] { en + ro }
}

enum Lexicon {
    // Product types (nouns). Keep forms folded (no diacritics, lowercase).
    static let entries: [LexiconEntry] = [
        // Audio
        .init(en: ["headphones", "headphone", "headset", "earphones", "earbuds", "earbud", "buds"], ro: ["casti", "casca"], isProductType: true),
        .init(en: ["speaker", "speakers"], ro: ["boxa", "boxe"], isProductType: true),
        .init(en: ["soundbar"], ro: ["soundbar"], isProductType: true),
        .init(en: ["microphone"], ro: ["microfon"], isProductType: true),
        .init(en: ["turntable"], ro: ["pickup", "pick-up"], isProductType: true),
        // Computers & peripherals
        .init(en: ["laptop", "notebook"], ro: ["laptop", "notebook"], isProductType: true),
        .init(en: ["keyboard"], ro: ["tastatura"], isProductType: true),
        .init(en: ["mouse"], ro: ["mouse", "maus"], isProductType: true),
        .init(en: ["monitor", "display"], ro: ["monitor"], isProductType: true),
        .init(en: ["webcam"], ro: ["camera web", "webcam"], isProductType: true),
        .init(en: ["router"], ro: ["router"], isProductType: true),
        .init(en: ["printer"], ro: ["imprimanta"], isProductType: true),
        .init(en: ["ssd"], ro: ["ssd"], isProductType: true),
        .init(en: ["hard drive", "hdd"], ro: ["hard disk", "hdd"], isProductType: true),
        .init(en: ["usb stick", "flash drive"], ro: ["stick usb", "memorie usb"], isProductType: true),
        .init(en: ["docking station", "dock", "usb hub", "hub"], ro: ["docking station", "hub usb", "hub"], isProductType: true),
        .init(en: ["mouse pad", "mousepad", "desk mat"], ro: ["mousepad", "mouse pad"], isProductType: true),
        .init(en: ["desk"], ro: ["birou"], isProductType: true),
        .init(en: ["office chair", "gaming chair", "chair"], ro: ["scaun"], isProductType: true),
        .init(en: ["graphics card", "gpu", "video card"], ro: ["placa video"], isProductType: true),
        .init(en: ["processor", "cpu"], ro: ["procesor"], isProductType: true),
        .init(en: ["motherboard"], ro: ["placa de baza"], isProductType: true),
        .init(en: ["power supply", "psu"], ro: ["sursa"], isProductType: true),
        .init(en: ["ram", "memory"], ro: ["memorie ram", "memorie"], isProductType: true),
        // Phones & tablets
        .init(en: ["phone", "smartphone"], ro: ["telefon", "smartphone"], isProductType: true),
        .init(en: ["tablet"], ro: ["tableta"], isProductType: true),
        .init(en: ["smartwatch", "smart watch"], ro: ["smartwatch", "ceas inteligent"], isProductType: true),
        .init(en: ["fitness tracker", "fitness band"], ro: ["bratara fitness", "bratara"], isProductType: true),
        .init(en: ["watch"], ro: ["ceas"], isProductType: true),
        .init(en: ["charger"], ro: ["incarcator"], isProductType: true),
        .init(en: ["power bank", "powerbank"], ro: ["baterie externa", "powerbank"], isProductType: true),
        .init(en: ["cable"], ro: ["cablu"], isProductType: true),
        .init(en: ["case", "cover"], ro: ["husa"], isProductType: true),
        .init(en: ["screen protector"], ro: ["folie protectie", "folie"], isProductType: true),
        .init(en: ["e-reader", "ereader", "ebook reader"], ro: ["ebook reader"], isProductType: true),
        // TV & photo
        .init(en: ["tv", "television"], ro: ["televizor", "tv"], isProductType: true),
        .init(en: ["projector"], ro: ["videoproiector", "proiector"], isProductType: true),
        .init(en: ["camera"], ro: ["camera", "aparat foto"], isProductType: true),
        .init(en: ["action camera"], ro: ["camera video sport", "camera sport"], isProductType: true),
        .init(en: ["drone"], ro: ["drona"], isProductType: true),
        .init(en: ["lens"], ro: ["obiectiv"], isProductType: true),
        .init(en: ["tripod"], ro: ["trepied"], isProductType: true),
        .init(en: ["console"], ro: ["consola"], isProductType: true),
        .init(en: ["controller", "gamepad"], ro: ["controller", "gamepad"], isProductType: true),
        // Home appliances
        .init(en: ["air fryer", "airfryer"], ro: ["friteuza cu aer cald", "friteuza", "airfryer"], isProductType: true),
        .init(en: ["vacuum cleaner", "vacuum"], ro: ["aspirator"], isProductType: true),
        .init(en: ["robot vacuum"], ro: ["aspirator robot"], isProductType: true),
        .init(en: ["coffee machine", "coffee maker", "espresso machine", "espresso maker"], ro: ["espressor", "cafetiera"], isProductType: true),
        .init(en: ["kettle"], ro: ["fierbator"], isProductType: true),
        .init(en: ["travel mug", "thermal mug", "insulated mug", "thermos", "tumbler"], ro: ["cana termica", "termos"], isProductType: true),
        .init(en: ["water bottle", "bottle"], ro: ["sticla de apa", "sticla", "recipient"], isProductType: true),
        .init(en: ["coffee grinder", "grinder"], ro: ["rasnita de cafea", "rasnita"], isProductType: true),
        .init(en: ["mug", "cup"], ro: ["cana"], isProductType: true),
        .init(en: ["blender"], ro: ["blender"], isProductType: true),
        .init(en: ["mixer"], ro: ["mixer"], isProductType: true),
        .init(en: ["toaster"], ro: ["prajitor de paine", "toaster"], isProductType: true),
        .init(en: ["microwave"], ro: ["cuptor cu microunde", "microunde"], isProductType: true),
        .init(en: ["oven"], ro: ["cuptor"], isProductType: true),
        .init(en: ["fridge", "refrigerator"], ro: ["frigider"], isProductType: true),
        .init(en: ["freezer"], ro: ["congelator", "lada frigorifica"], isProductType: true),
        .init(en: ["washing machine"], ro: ["masina de spalat rufe", "masina de spalat"], isProductType: true),
        .init(en: ["dryer"], ro: ["uscator"], isProductType: true),
        .init(en: ["dishwasher"], ro: ["masina de spalat vase"], isProductType: true),
        .init(en: ["air conditioner", "ac unit"], ro: ["aer conditionat"], isProductType: true),
        .init(en: ["air purifier"], ro: ["purificator de aer", "purificator"], isProductType: true),
        .init(en: ["humidifier"], ro: ["umidificator"], isProductType: true),
        .init(en: ["dehumidifier"], ro: ["dezumidificator"], isProductType: true),
        .init(en: ["fan"], ro: ["ventilator"], isProductType: true),
        .init(en: ["heater"], ro: ["calorifer", "aeroterma", "radiator"], isProductType: true),
        .init(en: ["iron"], ro: ["fier de calcat"], isProductType: true),
        .init(en: ["steam generator"], ro: ["statie de calcat"], isProductType: true),
        .init(en: ["hair dryer"], ro: ["uscator de par"], isProductType: true),
        .init(en: ["hair straightener", "straightener"], ro: ["placa de par", "placa de indreptat parul"], isProductType: true),
        .init(en: ["shaver", "razor"], ro: ["aparat de ras"], isProductType: true),
        .init(en: ["trimmer", "beard trimmer"], ro: ["trimmer", "masina de tuns"], isProductType: true),
        .init(en: ["toothbrush", "electric toothbrush"], ro: ["periuta de dinti", "periuta electrica"], isProductType: true),
        .init(en: ["scale"], ro: ["cantar"], isProductType: true),
        .init(en: ["lamp"], ro: ["lampa", "veioza"], isProductType: true),
        .init(en: ["light bulb", "bulb"], ro: ["bec"], isProductType: true),
        .init(en: ["pan", "frying pan"], ro: ["tigaie"], isProductType: true),
        .init(en: ["pot", "cookware"], ro: ["oala"], isProductType: true),
        .init(en: ["knife", "knives"], ro: ["cutit", "cutite"], isProductType: true),
        .init(en: ["mattress"], ro: ["saltea"], isProductType: true),
        .init(en: ["pillow"], ro: ["perna"], isProductType: true),
        // Tools & outdoors
        .init(en: ["drill", "cordless drill"], ro: ["masina de gaurit", "bormasina", "autofiletanta"], isProductType: true),
        .init(en: ["screwdriver"], ro: ["surubelnita"], isProductType: true),
        .init(en: ["backpack"], ro: ["rucsac"], isProductType: true),
        .init(en: ["bag"], ro: ["geanta"], isProductType: true),
        .init(en: ["suitcase", "luggage"], ro: ["troler", "valiza"], isProductType: true),
        .init(en: ["bike", "bicycle"], ro: ["bicicleta"], isProductType: true),
        .init(en: ["scooter", "e-scooter"], ro: ["trotineta"], isProductType: true),
        .init(en: ["helmet"], ro: ["casca de protectie"], isProductType: true),
        .init(en: ["tent"], ro: ["cort"], isProductType: true),
        .init(en: ["sleeping bag"], ro: ["sac de dormit"], isProductType: true),
        .init(en: ["running shoes", "sneakers", "shoes"], ro: ["pantofi sport", "adidasi", "pantofi"], isProductType: true),
        .init(en: ["jacket"], ro: ["geaca"], isProductType: true),
        .init(en: ["sunglasses"], ro: ["ochelari de soare"], isProductType: true),
        .init(en: ["toy"], ro: ["jucarie"], isProductType: true),
        .init(en: ["book"], ro: ["carte"], isProductType: true),
        // Food & drink (small shops sell these a lot)
        .init(en: ["coffee beans", "whole bean coffee", "coffee bean"], ro: ["cafea boabe", "cafea in boabe"], isProductType: true),
        .init(en: ["ground coffee"], ro: ["cafea macinata"], isProductType: true),
        .init(en: ["coffee capsules", "coffee pods", "capsules", "pods"], ro: ["capsule cafea", "capsule"], isProductType: true),
        .init(en: ["drip coffee bags", "drip coffee bag", "coffee drip bags", "coffee drip bag", "drip bags", "drip bag", "drip coffee"], ro: ["cafea drip bag", "cafea drip", "plicuri drip"], isProductType: true),
        .init(en: ["coffee"], ro: ["cafea"], isProductType: true),
        .init(en: ["tea"], ro: ["ceai"], isProductType: true),
        .init(en: ["wine"], ro: ["vin"], isProductType: true),
        .init(en: ["chocolate"], ro: ["ciocolata"], isProductType: true),
        .init(en: ["honey"], ro: ["miere"], isProductType: true),
        .init(en: ["olive oil"], ro: ["ulei de masline"], isProductType: true),
        .init(en: ["protein powder", "whey protein", "protein"], ro: ["proteina", "proteine"], isProductType: true),
        .init(en: ["vitamins", "supplement", "supplements"], ro: ["vitamine", "supliment", "suplimente"], isProductType: true),
        // Beauty
        .init(en: ["perfume", "fragrance", "eau de parfum"], ro: ["parfum", "apa de parfum"], isProductType: true),
        .init(en: ["shampoo"], ro: ["sampon"], isProductType: true),
        .init(en: ["face cream", "moisturizer", "cream"], ro: ["crema de fata", "crema"], isProductType: true),
        .init(en: ["sunscreen", "sun cream"], ro: ["protectie solara", "crema de protectie solara"], isProductType: true),
        .init(en: ["lipstick"], ro: ["ruj"], isProductType: true),
        // Clothes
        .init(en: ["t-shirt", "tshirt", "tee"], ro: ["tricou"], isProductType: true),
        .init(en: ["hoodie", "sweatshirt"], ro: ["hanorac"], isProductType: true),
        .init(en: ["sweater", "jumper"], ro: ["pulover"], isProductType: true),
        .init(en: ["jeans"], ro: ["blugi"], isProductType: true),
        .init(en: ["trousers", "pants"], ro: ["pantaloni"], isProductType: true),
        .init(en: ["dress"], ro: ["rochie"], isProductType: true),
        .init(en: ["shirt"], ro: ["camasa"], isProductType: true),
        .init(en: ["coat"], ro: ["palton"], isProductType: true),
        .init(en: ["boots"], ro: ["ghete", "cizme", "bocanci"], isProductType: true),
        .init(en: ["socks"], ro: ["sosete"], isProductType: true),
        .init(en: ["wallet"], ro: ["portofel"], isProductType: true),
        // Home & furniture
        .init(en: ["sofa", "couch"], ro: ["canapea"], isProductType: true),
        .init(en: ["bed"], ro: ["pat"], isProductType: true),
        .init(en: ["wardrobe"], ro: ["dulap", "sifonier"], isProductType: true),
        .init(en: ["table"], ro: ["masa"], isProductType: true),
        .init(en: ["shelf", "bookshelf", "bookcase"], ro: ["raft", "biblioteca"], isProductType: true),
        .init(en: ["rug", "carpet"], ro: ["covor"], isProductType: true),
        .init(en: ["curtains"], ro: ["perdele", "draperii"], isProductType: true),
        .init(en: ["bedding", "bed linen", "duvet cover"], ro: ["lenjerie de pat"], isProductType: true),
        .init(en: ["blanket", "duvet"], ro: ["patura", "pilota"], isProductType: true),
        .init(en: ["towel"], ro: ["prosop"], isProductType: true),
        .init(en: ["candle"], ro: ["lumanare"], isProductType: true),
        // Garden, sport, kids, pets, hobby
        .init(en: ["lawn mower", "mower"], ro: ["masina de tuns iarba", "motocositoare"], isProductType: true),
        .init(en: ["grill", "bbq", "barbecue"], ro: ["gratar"], isProductType: true),
        .init(en: ["yoga mat"], ro: ["saltea yoga", "saltea de yoga"], isProductType: true),
        .init(en: ["dumbbells", "dumbbell"], ro: ["gantere", "gantera"], isProductType: true),
        .init(en: ["treadmill"], ro: ["banda de alergare"], isProductType: true),
        .init(en: ["stroller", "pram"], ro: ["carucior"], isProductType: true),
        .init(en: ["car seat"], ro: ["scaun auto"], isProductType: true),
        .init(en: ["dog food"], ro: ["hrana caini", "hrana pentru caini"], isProductType: true),
        .init(en: ["cat food"], ro: ["hrana pisici", "hrana pentru pisici"], isProductType: true),
        .init(en: ["board game"], ro: ["joc de societate"], isProductType: true),
        .init(en: ["puzzle"], ro: ["puzzle"], isProductType: true),
        .init(en: ["guitar"], ro: ["chitara"], isProductType: true),
        .init(en: ["piano", "keyboard piano", "digital piano"], ro: ["pian", "pian digital"], isProductType: true),
        .init(en: ["tires", "tyres", "tire"], ro: ["anvelope", "anvelopa"], isProductType: true),
        .init(en: ["dash cam", "dashcam"], ro: ["camera auto", "camera de bord"], isProductType: true),

        // Attributes / features
        .init(en: ["wireless", "cordless"], ro: ["wireless", "fara fir"], isProductType: false),
        .init(en: ["bluetooth"], ro: ["bluetooth"], isProductType: false),
        .init(en: ["anc", "noise cancelling", "noise canceling", "noise-cancelling", "active noise cancellation"], ro: ["anc", "anulare zgomot", "anularea zgomotului", "anulare activa a zgomotului"], isProductType: false),
        .init(en: ["over-ear", "over ear"], ro: ["over-ear", "over ear"], isProductType: false),
        .init(en: ["on-ear", "on ear"], ro: ["on-ear", "on ear"], isProductType: false),
        .init(en: ["in-ear", "in ear", "true wireless", "tws"], ro: ["in-ear", "in ear", "true wireless", "tws"], isProductType: false),
        .init(en: ["mechanical"], ro: ["mecanica", "mecanic"], isProductType: false),
        .init(en: ["gaming"], ro: ["gaming"], isProductType: false),
        .init(en: ["waterproof", "water resistant"], ro: ["rezistent la apa", "impermeabil", "waterproof"], isProductType: false),
        .init(en: ["portable"], ro: ["portabil", "portabila"], isProductType: false),
        .init(en: ["smart"], ro: ["smart", "inteligent"], isProductType: false),
        .init(en: ["electric"], ro: ["electric", "electrica"], isProductType: false),
        .init(en: ["stainless steel"], ro: ["inox", "otel inoxidabil"], isProductType: false),
        .init(en: ["ergonomic"], ro: ["ergonomic", "ergonomica"], isProductType: false),
        .init(en: ["rgb"], ro: ["rgb"], isProductType: false),
        .init(en: ["automatic", "bean to cup", "bean-to-cup", "fully automatic"], ro: ["automat", "automata"], isProductType: false),
        .init(en: ["insulated", "thermal", "vacuum insulated"], ro: ["termic", "termica", "termoizolant"], isProductType: false),
        .init(en: ["usb-c", "usb c", "type-c", "type c"], ro: ["usb-c", "usb c", "type-c", "type c"], isProductType: false),
        .init(en: ["fast charging"], ro: ["incarcare rapida"], isProductType: false),
        .init(en: ["silent", "quiet"], ro: ["silentios", "silentioasa"], isProductType: false),
        .init(en: ["black"], ro: ["negru", "neagra", "negre"], isProductType: false),
        .init(en: ["white"], ro: ["alb", "alba", "albe"], isProductType: false),
        .init(en: ["blue"], ro: ["albastru", "albastra"], isProductType: false),
        .init(en: ["red"], ro: ["rosu", "rosie"], isProductType: false),
        .init(en: ["grey", "gray"], ro: ["gri"], isProductType: false),
        .init(en: ["pink"], ro: ["roz"], isProductType: false),
        .init(en: ["green"], ro: ["verde"], isProductType: false),
        .init(en: ["kids", "children", "child"], ro: ["copii", "copil"], isProductType: false),
        .init(en: ["men", "mens"], ro: ["barbati"], isProductType: false),
        .init(en: ["women", "womens"], ro: ["femei", "dama"], isProductType: false),
        .init(en: ["running"], ro: ["alergare"], isProductType: false),
        .init(en: ["sport", "sports"], ro: ["sport"], isProductType: false),
        .init(en: ["travel"], ro: ["calatorie", "calatorii"], isProductType: false),
        .init(en: ["office"], ro: ["birou"], isProductType: false),
        .init(en: ["outdoor"], ro: ["exterior", "outdoor"], isProductType: false),
        .init(en: ["large", "big"], ro: ["mare"], isProductType: false),
        .init(en: ["small", "compact", "mini"], ro: ["mic", "mica", "compact", "compacta", "mini"], isProductType: false),
        .init(en: ["wifi", "wi-fi"], ro: ["wifi", "wi-fi"], isProductType: false),
        .init(en: ["4k"], ro: ["4k"], isProductType: false),
        .init(en: ["oled"], ro: ["oled"], isProductType: false),
        .init(en: ["inverter"], ro: ["inverter"], isProductType: false),
    ]

    /// Words that add no meaning to a product search.
    static let stopwords: Set<String> = [
        // EN
        "a", "an", "the", "for", "with", "and", "or", "of", "to", "in", "on", "my", "me", "i", "want", "need",
        "looking", "find", "search", "best", "good", "great", "top", "quality", "high", "really", "very", "some",
        "something", "that", "which", "is", "are", "be", "it", "its", "this", "please", "buy", "new", "product",
        "products", "one", "who", "can", "should", "would", "like", "has", "have", "decent", "nice",
        "doesn", "don", "dont", "doesnt", "isn", "won", "t", "s", "out", "from", "makes", "make", "nothing", "too",
        "works", "work", "thing", "things", "stuff", "also", "while", "when", "where", "much", "many", "lot",
        "lots", "should", "must", "will", "get", "use", "using", "used", "easy", "well", "so", "but", "if", "than",
        "more", "less", "all", "any", "every", "you", "your", "we", "our", "they", "them", "what",
        // RO
        "un", "o", "niste", "pentru", "cu", "si", "sau", "de", "din", "la", "pe", "in", "care", "sa", "fie",
        "vreau", "caut", "imi", "trebuie", "cel", "cea", "cele", "cei", "mai", "bun", "buna", "bune", "buni",
        "foarte", "ceva", "este", "e", "al", "ale", "lui", "ei", "produs", "produse", "calitate", "doresc",
        "am", "nevoie", "un", "fi", "as", "vrea", "ca", "ma", "te", "nu", "prea", "sau", "dar", "daca", "cand",
        "unde", "mult", "multe", "tot", "toate", "orice", "lucru", "chestie", "folosesc", "folosit", "usor",
        "functioneze", "mearga", "merge", "cada", "cade", "imi", "meu", "mea", "mele", "tau",
    ]

    /// Accessory words: a title starting with one of these is an accessory, not the product itself.
    static let accessoryWords: Set<String> = [
        "husa", "case", "cover", "cablu", "cable", "adaptor", "adapter", "suport", "stand", "holder", "folie",
        "protector", "pernute", "ear", "earpads", "pads", "replacement", "inlocuire", "rezerva", "filtru",
        "filter", "curea", "strap", "band", "sticker", "skin", "geanta", "bag", "pouch", "accesoriu",
        "accesorii", "accessory", "accessories", "set", "kit", "piese", "spare", "dop", "dopuri", "tips",
    ]

    /// Words that turn a product into a different one: "drip coffee bags" are filled with coffee,
    /// "drip coffee filter bags" are empty paper. A title with one of these words is excluded
    /// unless the query itself asked for it.
    static let differentProduct: [(forms: Set<String>, words: [String])] = [
        (["drip coffee bags", "drip coffee bag", "coffee drip bags", "coffee drip bag", "drip bags", "drip bag", "drip coffee", "cafea drip bag", "cafea drip", "plicuri drip"],
         ["filter", "filters", "filtre", "paper", "hartie", "disposable", "empty", "goale", "packaging", "pouches", "dripper"]),
        (["coffee beans", "whole bean coffee", "coffee bean", "cafea boabe", "cafea in boabe"],
         ["grinder", "rasnita", "storage", "canister", "recipient", "container", "jar"]),
        (["coffee capsules", "coffee pods", "capsule cafea"],
         ["refillable", "reusable", "reutilizabile", "reutilizabila", "holder", "dispenser", "organizer"]),
    ]

    static func differentProductWords(for group: TermGroup) -> [String] {
        differentProduct.first { !$0.forms.isDisjoint(with: group.forms) }?.words ?? []
    }

    /// Words that signal "price matters".
    static let cheapWords: Set<String> = ["cheap", "cheapest", "budget", "affordable", "ieftin", "ieftina", "ieftine", "ieftini", "accesibil"]

    // MARK: Lookup

    /// Multi-word forms first so "noise cancelling" wins over "noise".
    static let formIndex: [(form: String, entry: Int)] = {
        var list: [(String, Int)] = []
        for (i, e) in entries.enumerated() {
            for f in e.allForms { list.append((f, i)) }
        }
        return list.sorted { $0.0.split(separator: " ").count > $1.0.split(separator: " ").count || ($0.0.split(separator: " ").count == $1.0.split(separator: " ").count && $0.0.count > $1.0.count) }
    }()
}
