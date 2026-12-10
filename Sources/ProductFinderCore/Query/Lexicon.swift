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
        .init(en: ["graphics card", "gpu", "video card"], ro: ["placa video", "placa grafica"], isProductType: true),
        .init(en: ["processor", "cpu"], ro: ["procesor"], isProductType: true),
        .init(en: ["motherboard"], ro: ["placa de baza"], isProductType: true),
        .init(en: ["power supply", "psu"], ro: ["sursa"], isProductType: true),
        .init(en: ["ram", "memory"], ro: ["memorie ram", "memorie"], isProductType: true),
        // Phones & tablets
        .init(en: ["phone", "smartphone"], ro: ["telefon", "telefoane", "smartphone"], isProductType: true),
        .init(en: ["refurbished", "renewed", "reconditioned"], ro: ["reconditionat", "reconditionata", "reconditionate", "reconditionati"], isProductType: false),
        .init(en: ["tablet"], ro: ["tableta"], isProductType: true),
        .init(en: ["smartwatch", "smart watch"], ro: ["smartwatch", "ceas inteligent"], isProductType: true),
        .init(en: ["fitness tracker", "fitness band"], ro: ["bratara fitness", "bratara inteligenta"], isProductType: true),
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
        .init(en: ["backpack", "backpacks", "rucksack", "school bag", "schoolbag"], ro: ["rucsac", "rucsacuri", "ghiozdan", "ghiozdane"], isProductType: true),
        .init(en: ["handbag", "shoulder bag", "crossbody bag", "tote bag", "bag"], ro: ["geanta", "genti", "poseta", "posete"], isProductType: true),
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

        // More fashion
        .init(en: ["beanie", "winter hat", "hat"], ro: ["caciula", "caciuli", "palarie"], isProductType: true),
        .init(en: ["cap", "baseball cap"], ro: ["sapca", "sepci"], isProductType: true),
        .init(en: ["scarf"], ro: ["fular", "esarfa"], isProductType: true),
        .init(en: ["gloves"], ro: ["manusi"], isProductType: true),
        .init(en: ["belt"], ro: ["curea", "curele"], isProductType: true),
        .init(en: ["skirt"], ro: ["fusta"], isProductType: true),
        .init(en: ["shorts"], ro: ["pantaloni scurti"], isProductType: true),
        .init(en: ["leggings"], ro: ["colanti"], isProductType: true),
        .init(en: ["vest", "gilet"], ro: ["vesta"], isProductType: true),
        .init(en: ["blazer"], ro: ["sacou"], isProductType: true),
        .init(en: ["suit"], ro: ["costum"], isProductType: true),
        .init(en: ["tie"], ro: ["cravata"], isProductType: true),
        .init(en: ["pajamas", "pyjamas"], ro: ["pijama", "pijamale"], isProductType: true),
        .init(en: ["swimsuit", "swimwear", "bikini", "swim shorts"], ro: ["costum de baie", "slip de baie"], isProductType: true),
        .init(en: ["bra"], ro: ["sutien"], isProductType: true),
        .init(en: ["underwear", "boxers", "briefs"], ro: ["lenjerie intima", "boxeri", "chiloti"], isProductType: true),
        .init(en: ["sandals"], ro: ["sandale"], isProductType: true),
        .init(en: ["slippers", "flip flops"], ro: ["papuci", "slapi"], isProductType: true),
        .init(en: ["parka", "puffer jacket", "down jacket"], ro: ["parka", "geaca de puf"], isProductType: true),
        .init(en: ["raincoat"], ro: ["pelerina de ploaie", "haina de ploaie"], isProductType: true),
        .init(en: ["umbrella"], ro: ["umbrela"], isProductType: true),
        .init(en: ["ring"], ro: ["inel"], isProductType: true),
        .init(en: ["necklace"], ro: ["colier", "lantisor"], isProductType: true),
        .init(en: ["earrings"], ro: ["cercei"], isProductType: true),
        .init(en: ["bracelet"], ro: ["bratara"], isProductType: true),
        .init(en: ["glasses", "eyeglasses"], ro: ["ochelari de vedere", "rame ochelari"], isProductType: true),
        // More electronics
        .init(en: ["memory card", "sd card", "microsd"], ro: ["card de memorie", "card microsd"], isProductType: true),
        .init(en: ["security camera", "surveillance camera", "ip camera"], ro: ["camera de supraveghere", "camera supraveghere"], isProductType: true),
        .init(en: ["video doorbell", "doorbell"], ro: ["sonerie video", "sonerie"], isProductType: true),
        .init(en: ["smart plug"], ro: ["priza inteligenta", "priza smart"], isProductType: true),
        .init(en: ["extension cord", "power strip"], ro: ["prelungitor"], isProductType: true),
        .init(en: ["ups"], ro: ["ups"], isProductType: true),
        .init(en: ["scanner"], ro: ["scanner"], isProductType: true),
        .init(en: ["steering wheel", "racing wheel"], ro: ["volan"], isProductType: true),
        .init(en: ["vr headset"], ro: ["ochelari vr"], isProductType: true),
        .init(en: ["walkie talkie"], ro: ["statie radio"], isProductType: true),
        .init(en: ["radio"], ro: ["radio"], isProductType: true),
        // More home & kitchen
        .init(en: ["armchair"], ro: ["fotoliu"], isProductType: true),
        .init(en: ["dresser", "chest of drawers"], ro: ["comoda"], isProductType: true),
        .init(en: ["mirror"], ro: ["oglinda"], isProductType: true),
        .init(en: ["wall clock"], ro: ["ceas de perete"], isProductType: true),
        .init(en: ["painting", "wall art", "canvas print"], ro: ["tablou", "tablouri"], isProductType: true),
        .init(en: ["vase"], ro: ["vaza"], isProductType: true),
        .init(en: ["plates", "dinner set"], ro: ["farfurii", "set farfurii"], isProductType: true),
        .init(en: ["drinking glasses", "wine glasses"], ro: ["pahare"], isProductType: true),
        .init(en: ["cutlery"], ro: ["tacamuri"], isProductType: true),
        .init(en: ["hob", "cooktop"], ro: ["plita"], isProductType: true),
        .init(en: ["range hood", "cooker hood"], ro: ["hota"], isProductType: true),
        .init(en: ["food processor", "stand mixer", "kitchen robot"], ro: ["robot de bucatarie"], isProductType: true),
        .init(en: ["juicer"], ro: ["storcator"], isProductType: true),
        .init(en: ["waffle maker"], ro: ["aparat de vafe"], isProductType: true),
        .init(en: ["sandwich maker"], ro: ["sandwich maker", "toaster sandwich"], isProductType: true),
        .init(en: ["multicooker", "slow cooker", "pressure cooker"], ro: ["multicooker", "oala sub presiune", "slow cooker"], isProductType: true),
        .init(en: ["bread maker"], ro: ["masina de paine", "aparat de paine"], isProductType: true),
        .init(en: ["sewing machine"], ro: ["masina de cusut"], isProductType: true),
        .init(en: ["stick vacuum", "cordless vacuum"], ro: ["aspirator vertical"], isProductType: true),
        .init(en: ["steam mop", "mop"], ro: ["mop"], isProductType: true),
        .init(en: ["clothes dryer", "tumble dryer"], ro: ["uscator de rufe"], isProductType: true),
        .init(en: ["clothes rack", "drying rack"], ro: ["uscator rufe", "uscator de rufe pliabil"], isProductType: true),
        .init(en: ["storage box"], ro: ["cutie depozitare"], isProductType: true),
        .init(en: ["lunch box"], ro: ["caserola", "cutie pranz"], isProductType: true),
        .init(en: ["baking tray"], ro: ["tava de copt", "tava"], isProductType: true),
        .init(en: ["cutting board"], ro: ["tocator"], isProductType: true),
        .init(en: ["french press"], ro: ["french press", "presa de cafea"], isProductType: true),
        .init(en: ["moka pot"], ro: ["ibric espresso", "moka"], isProductType: true),
        .init(en: ["teapot"], ro: ["ceainic"], isProductType: true),
        .init(en: ["ceiling light", "chandelier"], ro: ["lustra", "plafoniera"], isProductType: true),
        .init(en: ["led strip"], ro: ["banda led"], isProductType: true),
        .init(en: ["shower head"], ro: ["para de dus"], isProductType: true),
        .init(en: ["faucet", "tap"], ro: ["baterie chiuveta", "robinet"], isProductType: true),
        // More beauty & health
        .init(en: ["deodorant"], ro: ["deodorant"], isProductType: true),
        .init(en: ["shower gel", "body wash"], ro: ["gel de dus"], isProductType: true),
        .init(en: ["soap"], ro: ["sapun"], isProductType: true),
        .init(en: ["toothpaste"], ro: ["pasta de dinti"], isProductType: true),
        .init(en: ["conditioner"], ro: ["balsam de par", "balsam"], isProductType: true),
        .init(en: ["serum"], ro: ["ser"], isProductType: true),
        .init(en: ["foundation"], ro: ["fond de ten"], isProductType: true),
        .init(en: ["mascara"], ro: ["rimel", "mascara"], isProductType: true),
        .init(en: ["nail polish"], ro: ["oja"], isProductType: true),
        .init(en: ["epilator"], ro: ["epilator"], isProductType: true),
        .init(en: ["hair clipper", "clipper"], ro: ["masina de tuns par"], isProductType: true),
        .init(en: ["blood pressure monitor"], ro: ["tensiometru"], isProductType: true),
        .init(en: ["thermometer"], ro: ["termometru"], isProductType: true),
        .init(en: ["massager", "massage gun"], ro: ["aparat de masaj", "pistol de masaj"], isProductType: true),
        // More sport & outdoors
        .init(en: ["ball", "football", "basketball"], ro: ["minge"], isProductType: true),
        .init(en: ["racket", "tennis racket"], ro: ["racheta", "racheta tenis"], isProductType: true),
        .init(en: ["skis"], ro: ["schiuri", "ski"], isProductType: true),
        .init(en: ["ice skates", "skates"], ro: ["patine"], isProductType: true),
        .init(en: ["inline skates", "roller skates"], ro: ["role"], isProductType: true),
        .init(en: ["exercise bike", "stationary bike"], ro: ["bicicleta fitness", "bicicleta statica"], isProductType: true),
        .init(en: ["punching bag"], ro: ["sac de box"], isProductType: true),
        .init(en: ["boxing gloves"], ro: ["manusi de box"], isProductType: true),
        .init(en: ["weight bench"], ro: ["banca fitness"], isProductType: true),
        .init(en: ["resistance bands"], ro: ["benzi elastice", "benzi de rezistenta"], isProductType: true),
        .init(en: ["fishing rod"], ro: ["lanseta"], isProductType: true),
        .init(en: ["camping chair"], ro: ["scaun camping", "scaun pliabil"], isProductType: true),
        .init(en: ["flashlight", "torch", "headlamp"], ro: ["lanterna"], isProductType: true),
        .init(en: ["binoculars"], ro: ["binoclu"], isProductType: true),
        .init(en: ["skateboard"], ro: ["skateboard"], isProductType: true),
        .init(en: ["kayak"], ro: ["caiac"], isProductType: true),
        // Garden & DIY
        .init(en: ["garden hose", "hose"], ro: ["furtun"], isProductType: true),
        .init(en: ["chainsaw"], ro: ["drujba", "fierastrau cu lant"], isProductType: true),
        .init(en: ["angle grinder"], ro: ["polizor unghiular", "flex"], isProductType: true),
        .init(en: ["saw", "circular saw", "jigsaw"], ro: ["fierastrau", "fierastrau circular", "fierastrau pendular"], isProductType: true),
        .init(en: ["pressure washer"], ro: ["aparat de spalat cu presiune", "masina de spalat cu presiune"], isProductType: true),
        .init(en: ["generator"], ro: ["generator"], isProductType: true),
        .init(en: ["air compressor", "compressor"], ro: ["compresor"], isProductType: true),
        .init(en: ["water pump", "pump"], ro: ["pompa"], isProductType: true),
        .init(en: ["ladder"], ro: ["scara"], isProductType: true),
        .init(en: ["tool set", "tool kit", "toolbox"], ro: ["trusa scule", "set scule", "cutie scule"], isProductType: true),
        .init(en: ["hammer drill", "rotary hammer"], ro: ["ciocan rotopercutor", "rotopercutor"], isProductType: true),
        .init(en: ["impact driver", "impact wrench"], ro: ["masina de insurubat cu impact", "cheie cu impact"], isProductType: true),
        .init(en: ["welder", "welding machine"], ro: ["aparat de sudura", "invertor sudura"], isProductType: true),
        .init(en: ["hedge trimmer"], ro: ["masina de tuns gard viu", "foarfeca gard viu"], isProductType: true),
        .init(en: ["string trimmer", "grass trimmer", "brush cutter"], ro: ["trimmer iarba", "motocoasa"], isProductType: true),
        .init(en: ["leaf blower"], ro: ["suflanta frunze", "suflanta"], isProductType: true),
        .init(en: ["garden furniture", "patio furniture"], ro: ["mobilier gradina", "set mobilier gradina"], isProductType: true),
        .init(en: ["hammock"], ro: ["hamac"], isProductType: true),
        .init(en: ["pool", "swimming pool"], ro: ["piscina"], isProductType: true),
        .init(en: ["seeds"], ro: ["seminte"], isProductType: true),
        .init(en: ["plant pot", "flower pot", "planter"], ro: ["ghiveci", "ghivece"], isProductType: true),
        .init(en: ["paint"], ro: ["vopsea", "lavabila"], isProductType: true),
        // Car
        .init(en: ["motor oil", "engine oil"], ro: ["ulei motor"], isProductType: true),
        .init(en: ["car battery"], ro: ["baterie auto", "acumulator auto"], isProductType: true),
        .init(en: ["wiper blades", "wipers"], ro: ["stergatoare", "lamele stergator"], isProductType: true),
        .init(en: ["car charger"], ro: ["incarcator auto"], isProductType: true),
        .init(en: ["phone holder", "phone mount"], ro: ["suport telefon", "suport auto telefon"], isProductType: true),
        .init(en: ["car vacuum"], ro: ["aspirator auto"], isProductType: true),
        // Kids & babies
        .init(en: ["doll"], ro: ["papusa"], isProductType: true),
        .init(en: ["plush toy", "stuffed animal", "teddy bear"], ro: ["jucarie de plus", "ursulet de plus"], isProductType: true),
        .init(en: ["toy car", "rc car"], ro: ["masinuta", "masina teleghidata"], isProductType: true),
        .init(en: ["baby bottle"], ro: ["biberon"], isProductType: true),
        .init(en: ["diapers", "nappies"], ro: ["scutece"], isProductType: true),
        .init(en: ["crib", "cot"], ro: ["patut"], isProductType: true),
        .init(en: ["baby monitor"], ro: ["baby monitor", "monitor bebelusi"], isProductType: true),
        .init(en: ["high chair"], ro: ["scaun de masa bebelusi", "scaun de masa"], isProductType: true),
        .init(en: ["school supplies", "pencil case"], ro: ["penar"], isProductType: true),
        .init(en: ["lego"], ro: ["lego"], isProductType: true),
        // Pets
        .init(en: ["cat litter", "litter"], ro: ["nisip pisici", "asternut igienic"], isProductType: true),
        .init(en: ["dog collar", "collar"], ro: ["zgarda"], isProductType: true),
        .init(en: ["leash"], ro: ["lesa"], isProductType: true),
        .init(en: ["pet bed", "dog bed", "cat bed"], ro: ["culcus", "pat caini", "pat pisici"], isProductType: true),
        .init(en: ["aquarium", "fish tank"], ro: ["acvariu"], isProductType: true),
        .init(en: ["cat tree", "scratching post"], ro: ["ansamblu pisici", "copac pisici", "zgarietoare"], isProductType: true),
        // More food & drink
        .init(en: ["beer"], ro: ["bere"], isProductType: true),
        .init(en: ["whisky", "whiskey"], ro: ["whisky"], isProductType: true),
        .init(en: ["gin"], ro: ["gin"], isProductType: true),
        .init(en: ["pasta"], ro: ["paste"], isProductType: true),
        .init(en: ["rice"], ro: ["orez"], isProductType: true),
        .init(en: ["flour"], ro: ["faina"], isProductType: true),
        .init(en: ["nuts", "almonds"], ro: ["nuci", "migdale", "alune"], isProductType: true),
        .init(en: ["cookies", "biscuits"], ro: ["biscuiti"], isProductType: true),
        .init(en: ["syrup"], ro: ["sirop"], isProductType: true),
        .init(en: ["matcha"], ro: ["matcha"], isProductType: true),
        .init(en: ["energy drink"], ro: ["energizant", "bautura energizanta"], isProductType: true),
        // Books & media & office
        .init(en: ["notebook paper", "notepad", "journal"], ro: ["caiet", "agenda", "jurnal"], isProductType: true),
        .init(en: ["pen", "pens"], ro: ["pix", "stilou"], isProductType: true),
        .init(en: ["calculator"], ro: ["calculator de birou", "calculator stiintific"], isProductType: true),
        .init(en: ["vinyl", "vinyl record"], ro: ["vinil", "disc vinil"], isProductType: true),
        .init(en: ["video game"], ro: ["joc video", "joc ps5", "joc pc"], isProductType: true),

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
        .init(en: ["winter"], ro: ["iarna", "de iarna"], isProductType: false),
        .init(en: ["summer"], ro: ["vara", "de vara"], isProductType: false),
        .init(en: ["leather"], ro: ["piele", "din piele"], isProductType: false),
        .init(en: ["cotton"], ro: ["bumbac"], isProductType: false),
        .init(en: ["wool"], ro: ["lana"], isProductType: false),
        .init(en: ["wooden", "wood"], ro: ["lemn", "din lemn"], isProductType: false),
        .init(en: ["glass"], ro: ["din sticla"], isProductType: false),
        .init(en: ["non-stick", "nonstick"], ro: ["antiaderent", "antiaderenta"], isProductType: false),
        .init(en: ["polarized"], ro: ["polarizat", "polarizati", "polarizate"], isProductType: false),
        .init(en: ["hooded", "with hood"], ro: ["cu gluga"], isProductType: false),
        .init(en: ["acoustic"], ro: ["acustic", "acustica"], isProductType: false),
        .init(en: ["adjustable"], ro: ["reglabil", "reglabile", "reglabila"], isProductType: false),
        .init(en: ["orthopedic"], ro: ["ortopedic", "ortopedica"], isProductType: false),
        .init(en: ["organic", "bio"], ro: ["bio", "organic", "ecologic"], isProductType: false),
        .init(en: ["vegan"], ro: ["vegan", "vegana"], isProductType: false),
        .init(en: ["sugar free"], ro: ["fara zahar"], isProductType: false),
        .init(en: ["dark"], ro: ["neagra amaruie", "amaruie"], isProductType: false),
        .init(en: ["green"], ro: ["verde"], isProductType: false),
        .init(en: ["kids", "children", "child"], ro: ["copii", "copil"], isProductType: false),
        .init(en: ["men", "mens"], ro: ["barbati"], isProductType: false),
        .init(en: ["women", "womens"], ro: ["femei", "dama"], isProductType: false),
        .init(en: ["running"], ro: ["alergare"], isProductType: false),
        .init(en: ["sport", "sports"], ro: ["sport"], isProductType: false),
        .init(en: ["travel"], ro: ["calatorie", "calatorii"], isProductType: false),
        .init(en: ["office"], ro: ["de birou"], isProductType: false),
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
    /// Things that go on a device: a title with one of these is not the device itself.
    static let coverWords: Set<String> = [
        "husa", "huse", "case", "cases", "cover", "folie", "protector", "skin", "sticker", "pouch", "carcasa", "bumper",
        "tempered", "sticla", "holder", "suport",
    ]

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

    /// Colours, audiences and loose qualities: shop titles often leave them out, so they only
    /// help ranking and never decide whether a product is shown (nor narrow the shops' own search).
    static let softTerms: Set<String> = ["black", "white", "blue", "red", "grey", "pink", "green", "kids", "men", "women",
                                         "large", "small", "travel", "office", "running", "sport", "outdoor", "quiet",
                                         "portable", "smart", "electric", "winter", "summer"]

    /// Every form of every entry, for "is this a word the app knows?".
    static let knownForms: Set<String> = Set(entries.flatMap(\.allForms))

    /// Words that, right after a model number, name a different model: "iPhone 15 Pro", "Galaxy S24 FE".
    static let variantWords: Set<String> = ["pro", "pro+", "max", "plus", "ultra", "mini", "lite", "fe", "xl", "neo", "ti"]

    /// Right after a product line, these name a different model of it: "MacBook Air" is not "MacBook Pro",
    /// "AirPods Pro" is not "AirPods Max".
    static let lineVariantWords: Set<String> = variantWords.union(["air"])

    /// Titles that are plainly this kind of product without saying so: refurbished shops list
    /// "Samsung Galaxy S22 (8GB/128GB) Grade A", with no word "phone" in it.
    static let typeEvidence: [String: NSRegularExpression] = [
        "phone": try! NSRegularExpression(pattern: #"\b(galaxy (s|a|m) ?\d|galaxy note ?\d|galaxy z (fold|flip)|iphone ?\d|pixel \d|redmi (note )?\d|poco [a-z]\d|oneplus \d|nothing phone|moto (g|e|edge))"#),
        "graphics card": try! NSRegularExpression(pattern: #"\b(rtx|gtx|rx) ?\d{4}\b"#),
    ]

    /// Only for titles that aren't an accessory ("Husa Galaxy S22" is a case, not a phone).
    static func hasTypeEvidence(_ type: String, _ d: TextMatch.Doc) -> Bool {
        guard let rx = typeEvidence[type], !d.tokens.contains(where: accessoryWords.contains) else { return false }
        return rx.firstMatch(in: d.folded, range: NSRange(location: 0, length: (d.folded as NSString).length)) != nil
    }

    /// Words that mark a title as an accessory for a device when it is "for" it: "Case for Google Pixel 8".
    static let fitsOnWords: Set<String> = ["husa", "case", "cover", "folie", "protector", "skin", "sticker", "strap", "curea", "bumper"]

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
