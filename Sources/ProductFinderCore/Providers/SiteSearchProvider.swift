import Foundation

/// A shop searched directly through its own search page and read with `GenericShopParser`: adding a shop that
/// renders its results in HTML is one line in `sites`. Specialist shops are asked only about what they sell.
public struct SiteSearchProvider: ProductProvider {
    public struct Site: Sendable {
        public let name: String
        public let region: String
        /// Search page with `{q}` for the (Romanian) search words.
        public let searchURL: String
        /// One line for Settings.
        public let about: String
        /// Product types (`TermGroup.en`) the shop sells; nil = a general shop, asked about everything.
        public let focus: Set<String>?
    }

    /// Checked with saved pages: each returns at least 20 products with titles, prices and images.
    public static let sites: [Site] = [
        Site(name: "Carrefour", region: "RO", searchURL: "https://carrefour.ro/catalogsearch/result/?q={q}",
             about: "Romania · groceries, drinks, home and small appliances", focus: nil),
        Site(name: "Dedeman", region: "RO", searchURL: "https://www.dedeman.ro/ro/catalogsearch/result/?q={q}",
             about: "Romania · DIY, tools, garden, home", focus: diy),
        Site(name: "Noriel", region: "RO", searchURL: "https://www.noriel.ro/catalogsearch/result/?q={q}",
             about: "Romania · toys, games, baby", focus: kids),
        Site(name: "ITGalaxy", region: "RO", searchURL: "https://www.itgalaxy.ro/cauta/?q={q}",
             about: "Romania · laptops, PC parts, phones, electronics", focus: electronics),
    ]

    public static var all: [SiteSearchProvider] { sites.map { SiteSearchProvider(site: $0) } }
    public static var names: [String] { sites.map(\.name) }

    public var name: String { site.name }
    public var region: String { site.region }
    public let site: Site
    let client: HTTPClient

    public init(site: Site, client: HTTPClient = .shared) {
        self.site = site
        self.client = client
    }

    public func isRelevant(_ query: SearchQuery) -> Bool {
        guard let focus = site.focus else { return true }
        guard let type = query.productType else { return false }
        return focus.contains(type.en)
    }

    public func search(_ query: SearchQuery) async throws -> [Product] {
        let words = query.storeQueryRO.isEmpty ? query.raw : query.storeQueryRO
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        guard let q = words.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: site.searchURL.replacingOccurrences(of: "{q}", with: q)) else { return [] }
        let html = try await client.html(url, acceptLanguage: "ro-RO,ro;q=0.9,en;q=0.8")
        let found = GenericShopParser.parse(html, pageURL: url)
        if found.isEmpty && ParseUtil.looksLikeChallenge(html) { throw FetchError.blocked("challenge page") }
        return found.map { p in
            var p = p
            p.store = site.name
            return p
        }
    }

    // MARK: What the specialist shops sell

    static let diy: Set<String> = [
        "drill", "screwdriver", "chainsaw", "angle grinder", "saw", "pressure washer", "generator", "air compressor",
        "water pump", "ladder", "tool set", "hammer drill", "impact driver", "welder", "hedge trimmer", "string trimmer",
        "leaf blower", "lawn mower", "garden hose", "garden furniture", "hammock", "pool", "seeds", "plant pot", "paint",
        "grill", "faucet", "shower head", "ceiling light", "lamp", "light bulb", "led strip", "extension cord",
        "storage box", "heater", "fan", "air conditioner", "dehumidifier", "mirror", "shelf", "rug", "curtains",
        "flashlight", "camping chair", "motor oil", "car battery", "wiper blades", "smart plug", "security camera",
        "video doorbell", "wall clock", "towel", "bedding", "mattress", "pillow", "pan", "pot", "knife", "plates",
        "drinking glasses", "cutlery", "baking tray", "cutting board", "candle", "vase", "clothes rack",
    ]

    static let kids: Set<String> = [
        "toy", "board game", "puzzle", "doll", "plush toy", "toy car", "lego", "stroller", "car seat", "baby bottle",
        "diapers", "crib", "baby monitor", "high chair", "school supplies", "scooter", "ball", "video game",
    ]

    static let electronics: Set<String> = [
        "headphones", "speaker", "soundbar", "microphone", "laptop", "keyboard", "mouse", "monitor", "webcam", "router",
        "printer", "ssd", "hard drive", "usb stick", "docking station", "mouse pad", "graphics card", "processor",
        "motherboard", "power supply", "ram", "phone", "tablet", "smartwatch", "fitness tracker", "charger", "power bank",
        "cable", "e-reader", "tv", "projector", "camera", "action camera", "drone", "console", "controller",
        "memory card", "security camera", "ups", "scanner", "steering wheel", "vr headset", "office chair", "desk",
    ]
}
