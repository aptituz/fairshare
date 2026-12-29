// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum MerchantDetector {
    private static let merchants: [(String, [String])] = [
        ("star Tankstelle", ["startankstelle", "star station", "star tank", "star ts"]),
        ("HEM Tankstelle", ["hem station", "hem tank", "hem ts"]),
        ("BFT Tankstelle", ["bft station", "bft tank", "bft ts"]),
        ("Lolle & Bolle", ["lolle und bolle"]), ("Rock und Rolli", ["rock rolli"]),
        ("McPaper", ["mc paper", "mcpaperag"]),
        (
            "Schley’s Blumenparadies",
            ["schleys blumenparadie", "schleys blumenparadies", "schley blumenparadies", "schleys blumenparad", "schley s blumenparad"]
        ),
        ("büroshop24", ["bueroshop 24", "buroshop 24"]),
        ("EasyPark", ["easy park"]), ("ParkNow", ["park now"]), ("ParkDepot", ["park depot"]),
        ("PayByPhone", ["pay by phone"]), ("Q Park", ["qpark"]),
        ("REWE", ["rewe", "rewemarkt", "rewecenter", "rewedigital"]),
        ("Perfetto Caffè", ["perfetto cafe", "perfetto caffe", "perfettocaffe", "perfetto mulheim", "perfetto muelheim"]),
        ("Bazzar Caffè", ["bazzar cafe"]),
        ("Café Hüftgold", ["cafe hueftgold"]),
        ("Chicco di Caffè", ["chicco di cafe"]),
        ("Perfetto", ["perfetto", "perfettomarkt", "perfettofood", "perfetto gourmet"]),
        ("TicketPAY", ["ticketpayeu", "ticketpay eu", "ticket pay eu", "ticket pay"]),
        ("Ticketmaster", ["ticket master"]), ("Eventim", ["ctseventim", "cts eventim"]),
        ("Picnic", ["picnic"]), ("EDEKA", ["edeka", "edekamarkt", "edk mk ratingen"]),
        ("ALDI", ["aldi", "aldisued", "aldinord"]), ("Lidl", ["lidl"]),
        ("Kaufland", ["kaufland"]), ("PENNY", ["penny", "penny markt", "pennymarkt", "pennyfiliale"]),
        ("Netto", ["netto marken", "netto md", "netto markendiscount"]),
        ("tegut", ["tegut"]), ("denn's Biomarkt", ["denns biomarkt", "denn s biomarkt"]),
        ("Alnatura", ["alnatura"]), ("flaschenpost", ["flaschenpost"]),
        ("dm", ["dm drogerie", "dm markt", "dm drogeriemarkt", "dm fil"]),
        ("Rossmann", ["rossmann", "rossman", "dirkrossman", "dirkrossmann", "rossmannfiliale", "rossmannmarkt"]),
        (
            "Müller",
            [
                "mueller drogerie", "muller drogerie", "muller handels", "mueller handels",
                "muller handelsgmbh", "mueller handelsgmbh", "mullerdrogerie", "muellerdrogerie",
                "drogerie muller", "drogerie mueller", "muller filiale", "mueller filiale",
                "muller fil", "mueller fil", "muller de", "mueller de",
            ]
        ),
        ("SIXT", ["sixt", "sixtrentacar", "sixtse"]),
        ("Europcar", ["europcar", "europcariberia", "keddy by europcar"]),
        ("Hertz", ["hertz", "hertzrentacar", "hertzespana"]),
        ("Avis", ["avis", "avisrentacar", "avisbudget", "avisalquile"]),
        ("Budget", ["budget rent", "budget car", "budget alquiler", "budgetrentacar", "budget rac"]),
        ("Enterprise", ["enterprise rent", "enterpriserentacar", "enterpriserent", "enterprise rac", "enterprise alquiler"]),
        ("Alamo", ["alamo rent", "alamo car", "alamorentacar", "alamo rac"]),
        ("National Car Rental", ["national car rental", "nationalcar", "nationalcarhire"]),
        ("Dollar", ["dollar rent", "dollar car", "dollarrentacar"]),
        ("Thrifty", ["thrifty", "thriftyrentacar"]),
        ("Green Motion", ["green motion", "greenmotion"]),
        ("Goldcar", ["goldcar", "gold car rental", "goldcarrental", "goldcarspain"]),
        ("Centauro", ["centauro", "centaurorentacar", "centaurorent"]),
        ("OK Mobility", ["ok mobility", "okmobility", "ok rent", "okrentacar", "ok rentacar"]),
        ("Record go", ["record go", "recordgo", "record rent", "recordrentacar"]),
        ("Drivalia", ["drivalia", "leasys rent"]), ("ClickRent", ["clickrent", "click rent"]),
        ("Wiber", ["wiber", "wiberrentacar"]), ("Gobycar", ["gobycar"]),
        ("CICAR", ["cicar", "canary islands car"]), ("Cabrera Medina", ["cabrera medina", "cabreramedina"]),
        ("AutoReisen", ["autoreisen", "auto reisen"]), ("TopCar", ["topcar", "top car auto"]),
        ("Hiper Rent a Car", ["hiper rent", "hiperrentacar"]),
        ("Vanrell", ["vanrell", "rentacar vanrell"]), ("ROIG", ["roig rent", "roig car"]),
        ("MalagaCar", ["malagacar", "malaga car rental"]), ("Delpaso", ["delpaso car", "delpasocarhire"]),
        ("Marbesol", ["marbesol"]), ("Orlando Rent a Car", ["orlando rent", "orlandorentacar"]),
        ("PlusCar", ["pluscar", "plus car rental"]), ("Turisprime", ["turisprime"]),
        ("Amazon", ["amazon", "amzn", "amznmktp", "amazonmktplace", "amzndigital"]),
        ("Zalando", ["zalando"]), ("IKEA", ["ikea"]), ("OTTO", ["otto payments", "otto de"]),
        ("Coolblue", ["cool blue", "coolbluede", "coolbluebv"]), ("Cyberport", ["cyber port"]),
        ("Mindfactory", ["mind factory"]), ("Notebooksbilliger", ["notebooks billiger", "notebooksbilligerde"]),
        ("Alternate GmbH", ["alternate de", "alternatede"]), ("Computeruniverse", ["computer universe"]),
        ("eBay", ["ebay"]), ("MediaMarkt", ["mediamarkt", "media markt"]),
        ("Saturn", ["saturn elektro"]), ("OBI", ["obi markt", "obi baumarkt"]),
        ("Hornbach", ["hornbach"]), ("BAUHAUS", ["bauhaus"]),
        ("Deutsche Bahn", ["deutsche bahn", "db vertrieb", "db fernverkehr", "db regio", "db bahn"]),
        ("Rheinbahn", ["rheinbahn"]), ("FlixBus", ["flixbus", "flixmobility"]),
        ("Uber", ["uber trip", "uber bv"]), ("Aral", ["aral"]),
        ("Shell", ["shell", "shellstation", "shelltankstelle", "shell station", "shell tankstelle", "shell deutschland"]),
        ("Esso", ["esso", "esso station", "esso tankstelle"]),
        ("TotalEnergies", ["totalenergies", "total energies", "total tankstelle", "total station", "totaltankstelle"]),
        ("Gothaer", ["gothaer", "gothaerversicherung", "gothaer versicherung", "barmenia gothaer"]),
        ("Allianz", ["allianz versicherung", "allianz lebensversicherung", "allianz private"]),
        ("HUK-COBURG", ["huk coburg", "huk24", "hukcoburg"]),
        ("AXA", ["axa versicherung", "axa krankenversicherung"]),
        ("Barmenia", ["barmenia"]), ("ERGO", ["ergo versicherung", "ergo lebensversicherung"]),
        ("R+V", ["r v versicherung", "r v allgemeine"]), ("DEVK", ["devk"]),
        ("CosmosDirekt", ["cosmosdirekt", "cosmos lebensversicherungs"]),
        (
            "WGV",
            [
                "wgv", "wgv versicherung", "wgv versicherungen", "wgv lebensversicherung", "wgv himmelblau",
                "wuertt gemeinde versicherung", "wurtt gemeinde versicherung",
                "wuerttembergische gemeinde versicherung", "wurttembergische gemeinde versicherung",
            ]
        ),
        ("ADAC", ["adac"]), ("JET", ["jet tankstelle", "jet station"]),
        ("AVIA", ["avia tankstelle", "avia station"]), ("Westfalen", ["westfalen tankstelle"]),
        ("Fressnapf", ["fressnapf"]), ("Deichmann", ["deichmann"]), ("Thalia", ["thalia"]),
        ("Decathlon", ["decathlon"]), ("Douglas", ["parfumerie douglas", "douglas de"]),
        ("toom", ["toom baumarkt"]), ("Tchibo", ["tchibo"]), ("Action", ["action deutschland"]),
        ("LVM", ["lvm versicherung"]), ("Vattenfall", ["vattenfall"]), ("E.ON", ["e on energie"]),
        ("Netflix", ["netflix"]), ("Spotify", ["spotify"]), ("Disney+", ["disney plus", "disneyplus"]),
        (
            "Apple",
            [
                "apple com bill", "apple com", "applecom", "apple services", "apple distribution",
                "apple distr", "apple dist", "apple retail", "apple store", "applestore",
                "apple gmbh", "apple inc", "apple ireland", "apple europe", "apple media",
                "apple music", "apple one", "apple tv", "applecare", "apple care",
                "apple online", "itunes", "itunes com", "app store", "appstore", "icloud",
            ]
        ),
        (
            "Google",
            [
                "google play", "googleplay", "google youtube", "google cloud", "google one", "googleone",
                "google store", "googlestore", "google storage", "google services", "google workspace",
                "google payment", "google payments", "google ireland", "google commerce", "google llc",
                "google germany", "google gmbh", "google ads", "google drive", "google photos",
                "google tv", "google com", "googlecom", "g co helppay",
            ]
        ),
        ("Microsoft", ["microsoft", "msft", "msbill", "xbox"]), ("Vodafone", ["vodafone"]),
        ("Telekom", ["telekom", "t mobile"]), ("O₂", ["telefonica germany", "o2 germany", "telefonica o2"]),
        ("1&1", ["1 1 telecom", "1 1 internet", "1 1 mail", "1 1 mobilfunk", "1 1 drillisch"]),
        ("DHL", ["dhl paket", "deutsche post dhl"]),
        ("Lieferando", ["lieferando", "takeaway com"]), ("Wolt", ["wolt"]),
        ("McDonald’s", ["mcdonalds", "mc donalds", "mcdonald s"]),
        (
            "60 seconds to napoli",
            [
                "60 secondstonapoli", "60seconds to napoli", "60 seconds tonapoli", "60seconds tonapoli",
                "60 secondi to napoli", "60secondstonapol", "60 seconds to napol",
            ]
        ),
        ("Copenhagen Coffee Lab", ["cph coffee lab", "cphcoffeelab", "cph coffeelab", "cphcoffee lab"]),
        ("Burger King", ["burger king", "burgerking"]), ("Starbucks", ["starbucks"]),
        ("Shop Apotheke", ["shop apotheke", "shopapotheke", "redcare", "redcare pharmacy"]),
        ("MAXMO Apotheke", ["maxmo", "maxmo apotheke"]),
        ("easyApotheke", ["easyapotheke", "easy apotheke"]),
        ("Apo.com", ["apo com", "apotheke de"]),
        ("Apodiscounter", ["apodiscounter", "apo discounter"]),
        ("Apo-Rot", ["apo rot", "aporot"]),
        ("Medikamente per Klick", ["medikamente per klick", "medikamenteperklick"]),
        ("Zur Rose", ["zur rose", "zur rose apotheke"]),
        ("Bäckerei Terbuyken", ["terbuyken"]),
        ("Bäckerei Schollin", ["schollin"]),
        ("Bäckerei Horsthemke", ["horsthemke"]),
        ("Döbbe Bäckereien", ["doebbe", "dobbe"]),
        ("Bäckerei Merzenich", ["merzenich"]),
        ("Bäckerei Oebel", ["oebel"]),
        ("Bäckerei Stinges", ["stinges"]),
        ("Bäckerei Hosselmann", ["hosselmann"]),
        ("Bäckerei Krimphove", ["krimphove"]),
        ("Bäckerei Geiping", ["geiping"]),
        ("Bäckerei Middelberg", ["middelberg"]),
        ("Bäckerei Westerhorstmann", ["westerhorstmann"]),
        ("Bäckerei Schriewersmann", ["schriewersmann"]),
        ("Bäckerei Müllejans", ["muellejans", "mullejans"]),
        ("Bäckerei Steinbrink", ["steinbrink"]),
        ("Bäckerei Evertzberg", ["evertzberg"]),
        ("Bäckerei Tollkötter", ["tollkoetter", "tollkotter"]),
        ("Bäckerei Große-Bölting", ["grosse boelting", "grosse bolting", "grosseboelting"]),
        ("Malzers Backstube", ["malzers", "malzer s", "detlef malzers"]),
        ("Bäckerei Gilgen's", ["gilgens", "gilgen s"]),
        ("Bäckerei von Allwörden", ["allwoerden", "allworden", "von allwoerden", "von allworden"]),
        ("Bäckerei Höflinger", ["hoeflinger", "hoflinger"]),
        ("Bäckerei Zöttl", ["zoettl", "zottl"]),
        ("Bäckerei Kistenpfennig", ["kistenpfennig"]),
        ("Bäckerei Steiskal", ["steiskal"]),
        ("Bäckerei Ganseforth", ["ganseforth"]),
        ("Bäckerei Bosselmann", ["bosselmann"]),
        ("Bäckerei Göing", ["goeing"]),
        ("Bäckerei Langrehr", ["langrehr"]),
        ("pappert's", ["papperts", "pappert s"]),
        ("Schäfer's", ["schaefers", "schafer s", "schaefer s", "schaefers brot"]),
        ("Die Lohners", ["die lohners", "lohners"]),
        ("Bäckerei Oehme", ["oehme brot", "oehme brot und kuchen"]),
        ("Bäckerei Hinkel", ["josef hinkel"]),
        ("Bäckerei Heberer", ["wiener feinbaecker", "wiener feinbacker"]),
        ("K&U Bäckerei", ["k u baeckerei", "k u backerei", "k und u baeckerei", "k und u backerei"]),
    ]

    // Family-name bakeries matched only on card payments to avoid false positives on personal transfers.
    private static let cardOnlyBakeries: [String: String] = [
        "buesch": "Bäckerei Büsch",
        "oehme": "Bäckerei Oehme",
        "schueren": "Ihr Bäcker Schüren",
        "schuren": "Ihr Bäcker Schüren",
        "hinkel": "Bäckerei Hinkel",
        "puppe": "Bäckerei Puppe",
        "behmer": "Bäckerei Behmer",
        "heberer": "Bäckerei Heberer",
        "steinecke": "Meisterbäckerei Steinecke",
        "ihle": "Landbäckerei Ihle",
        "sehne": "Sehne Backwaren",
        "hoenen": "Bäckerei Hoenen",
        "grobe": "Bäckermeister Grobe",
        "essmann": "Essmann's Backstube",
        "essmanns": "Essmann's Backstube",
    ]

    private static let aliases = Dictionary(
        uniqueKeysWithValues: merchants.flatMap { name, names in
            names.map { ($0, name) }
        })

    private static func tokens(_ text: String) -> [String] {
        text.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "de_DE")
        )
        .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    private static func transliteratedTokens(_ text: String) -> [String] {
        let expanded =
            text
            .replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "Ä", with: "Ae")
            .replacingOccurrences(of: "ö", with: "oe").replacingOccurrences(of: "Ö", with: "Oe")
            .replacingOccurrences(of: "ü", with: "ue").replacingOccurrences(of: "Ü", with: "Ue")
            .replacingOccurrences(of: "ß", with: "ss")
        return tokens(expanded)
    }

    private static let catalog: [String: String] = {
        var result = [String: String]()
        for group in GermanMerchants.groups {
            for entry in group.names.split(separator: "|") {
                let name = String(entry)
                for parts in [tokens(name), transliteratedTokens(name)] {
                    result[parts.joined(separator: " ")] = name
                    if parts.joined().count >= 5 { result[parts.joined()] = name }
                }
            }
        }
        return result
    }()

    // The turnover PDF puts the card marker after the counterparty instead of before it.
    private static func isVisaExport(_ lines: [Substring]) -> Bool {
        guard lines.count >= 2, let first = lines.first, let last = lines.last,
            !bookingHeadings.contains(tokens(String(first)).prefix(2).joined(separator: " "))
        else { return false }
        return last.wholeMatch(of: #/(?i)VISA Debitkartenumsatz vom \d{2}\.\d{2}\.\d{4}/#) != nil
    }

    // Provider labels are hints only. Never use them directly for budget rules.
    static func providerSuggestion(_ details: String) -> (name: String, type: String?)? {
        let party = counterparty(details)
        let fields = details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        let card = isVisaExport(fields) || details.lowercased().hasPrefix("kartenzahlung")
        let label: String
        var terminal = false
        if let match = party.firstMatch(of: #/(?i)^(?:sumup|zettle|izettle|sq|spc|ccv|sp|ls)[ .*]+(.+)/#),
            card || party.contains("*")
        {
            label = String(match.1)
            terminal = true
        } else if let match = party.firstMatch(of: #/(?i)^paypal\s*\*\s*(.+)/#) {
            label = String(match.1)
        } else if let match = party.firstMatch(of: #/(?i)^(.+?)\s+-\s+(?:paypal|mollie|buckaroo)$/#) {
            label = String(match.1)
        } else if party.lowercased().hasPrefix("paypal "),
            let match = fields.joined(separator: " ").firstMatch(of: #/(?i)\bihr einkauf bei\s+([^,;/]+)/#)
        {
            label = String(match.1)
        } else {
            return nil
        }

        return providerLabel(label, terminal: terminal)
    }

    private static func providerBrand(_ key: String) -> (name: String, type: String?)? {
        switch key {
        case "tripper": return ("Tripper", "Freizeit")
        case "palma de mallorca aquarium": return ("Palma Aquarium", "Freizeit")
        case let s where s.hasPrefix("stiftungwar "): return ("Stiftung Warentest", nil)
        case "action house": return ("Action House", "Freizeit")
        case "teamore": return ("teAmore", "Café")
        case let s where s.hasPrefix("haiky asian "): return ("Haiky Asian Food", "Restaurant")
        case let s where s.hasPrefix("die kaffee priv"): return ("Die Kaffee", "Rösterei")
        default: return nil
        }
    }

    private static func providerLabel(_ label: String, terminal: Bool) -> (name: String, type: String?)? {
        let components = label.split(whereSeparator: { ". *".contains($0) })
        let parts = components.prefix {
            !$0.contains(where: \.isNumber) && !["gmbh", "bv", "ltd", "sa"].contains($0.lowercased())
        }
        let name = parts.joined(separator: " ")
        guard (3...45).contains(name.count), name.allSatisfy({ $0.isLetter || " &'-".contains($0) }),
            !["ihr einkauf", "paypal", "souvenirs", "europe", "zahlung", "payments"].contains(name.lowercased())
        else { return nil }
        let key = tokens(name).joined(separator: " ")
        if let known = providerBrand(key) { return known }
        if let known = self.name(in: name) { return (known, businessType(for: known)) }
        let type = businessType(for: name)
        if type != nil { return (name, type) }
        guard terminal, parts.count == components.count || parts.count > 1,
            !key.hasPrefix("vof "), !key.hasPrefix("stichting "),
            !key.hasPrefix("stadtdienste "), parts.last?.count != 1, parts.last?.lowercased() != "sch"
        else { return nil }
        let hint: String?
        switch key {
        case let s where s.contains("brotkorb") || s.hasSuffix(" brotkor"): hint = "Bäckerei"
        case let s where s.contains("kochshop") || s.contains("gift shop"): hint = "Einzelhandel"
        case let s where s.hasSuffix(" catering"): hint = "Restaurant"
        default: hint = nil
        }
        return (name, hint)
    }

    static func extractedBusiness(in details: String) -> String? {
        let lines = details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        guard let first = lines.first else { return nil }
        let heading = tokens(String(first)).joined(separator: " ")
        let export = isVisaExport(lines)
        let card = export || heading.hasPrefix("kartenzahlung")
        let directDebit = heading == "basislastschrift"
        guard card || directDebit, lines.count > 1 else { return nil }
        // DKB uses dots as spaces and a slash before the location and card metadata.
        let field = lines[export ? 0 : 1].prefix { $0 != "/" }
        var words = field.split(whereSeparator: { ". *#;:".contains($0) }).map(String.init)
        guard let prefix = words.first?.lowercased() else { return nil }
        let processors = ["paypal", "sumup", "adyen", "stripe", "mollie", "klarna", "zettle", "izettle"]
        if processors.contains(prefix) || (export && ["sq", "spc", "ccv", "ls", "sp"].contains(prefix)) {
            guard card else { return nil }
            words.removeFirst()
        }
        guard let start = words.first?.lowercased(),
            !["europe", "payments", "payment", "karte", "visa", "mastercard", "ec", "www", "pos", "sepa", "lastschrift", "geldautomat"]
                .contains(start)
        else { return nil }
        return businessLabel(words, card: card, export: export)
    }

    private static func businessLabel(_ raw: [String], card: Bool, export: Bool) -> String? {
        var words = raw
        let suffixes = ["gmbh", "ag", "kg", "ohg", "gbr", "ug", "mbh", "ltd", "fil", "filiale", "terminal"]
        let suffix = words.firstIndex { suffixes.contains($0.lowercased()) }
        guard card || suffix != nil else { return nil }
        if let suffix { words = Array(words.prefix(suffix)) }
        while let last = words.last, last.first?.isNumber == true { words.removeLast() }
        let name = words.joined(separator: " ")
        guard (3...55).contains(name.count), name.filter(\.isLetter).count >= 3,
            name.range(of: #"[0-9]{4}|@|https"#, options: .regularExpression) == nil
        else { return nil }
        // Avoid promoting a person, a lone city or an opaque terminal label to a business.
        if export && suffix == nil {
            guard words.count >= 2, businessType(for: name) != nil else { return nil }
        }
        return name
    }

    private static let wordTypes: [String: String] = {
        var result = [String: String]()
        for token in [
            "backer", "baecker", "backerei", "baeckerei", "backereien", "baeckereien",
            "backhaus", "backhus", "backstube", "backstuben", "backshop", "backwaren", "backwerk",
            "brothaus", "brotmanufaktur", "brotwerk", "brotkultur", "backkultur", "backkunst",
            "backparadies", "backwelt", "backtreff", "backmanufaktur", "backerhaus", "baeckerhaus",
            "backermeister", "baeckermeister", "feinbacker", "feinbaecker", "landbacker", "landbaecker",
            "butterbacker", "butterbaecker", "konditorei", "konditoreien", "konditor",
            "bakery", "bakeshop", "bakehouse", "boulangerie", "patisserie", "croissanterie",
            "panaderia", "panaderias", "pasteleria", "pastelerias", "pastisseria", "pasticceria",
            "panificio", "obrador", "fleca", "bakkerij", "bakker",
        ] { result[token] = "Bäckerei" }
        for token in [
            "elektronik", "elektronikmarkt", "elektromarkt", "computerhandel", "computershop",
            "elektrofachmarkt", "elektronikhandel", "electronics",
        ] { result[token] = "Elektronik" }
        for token in [
            "restaurant", "ristorante", "restaurante", "pizzeria", "trattoria", "gasthaus", "bistro",
            "pizza", "osteria", "gasthof", "gastronomie", "brauhaus", "taverna", "taqueria",
            "ramen", "cantina", "asador", "meson", "pizzaria", "restaurantes", "hamburgueseria",
            "imbiss", "doner", "doener", "kebab", "sushi", "tapas", "grill", "brasserie", "steakhouse",
        ] { result[token] = "Restaurant" }
        for token in [
            "rosterei", "roesterei", "rostereien", "roestereien", "kaffeerosterei", "kaffeeroesterei",
            "kaffeeroster", "kaffeeroester", "roastery", "torrefazione", "tostadero", "tostadores",
            "koffiebranderij", "branderij",
        ] { result[token] = "Rösterei" }
        for token in [
            "cafe", "caffe", "kaffeebar", "espressobar", "kaffeestube", "coffeelab", "coffeeshop", "coffeehouse", "coffeebar", "kaffeehaus",
            "cafeteria", "eiscafe", "eisdiele", "gelateria",
        ] { result[token] = "Café" }
        for token in [
            "tankstelle", "tankstation", "gasolinera", "tankstellen", "tankstellenshop", "tankautomat", "tankcenter", "autohof", "tankshop",
        ] { result[token] = "Tankstelle" }
        for token in [
            "apotheke", "apotheken", "apothek", "apothe", "apoth",
            "farmacia", "farmacias", "pharmacy", "pharmacie", "apotheek", "apotek",
        ] { result[token] = "Apotheke" }
        for token in ["hotel", "hostel", "pension", "apartamentos"] { result[token] = "Unterkunft" }
        for token in [
            "parkhaus", "parkplatz", "parking", "aparcamiento", "parkgarage", "tiefgarage",
            "parkautomat", "parkscheinautomat", "parkschein", "parkticket", "parkgebuhr", "parkgebuhren",
            "parkgebuehr", "parkgebuehren", "handyparken", "parkraum", "parkdeck", "parkhauser",
        ] { result[token] = "Parken" }
        for token in [
            "supermarkt", "supermarket", "supermarkets", "supermercado", "supermercados",
            "supermercat", "supermercats", "biomarkt",
        ] { result[token] = "Supermarkt" }
        for token in ["freibad", "hallenbad", "allwetterbad", "parkbad", "aquarium", "zeeaquarium", "zooparc"] {
            result[token] = "Freizeit"
        }
        result["parkenklinikum"] = "Parken"
        result["parkeren"] = "Parken"
        result["autowaschanlage"] = "Autowäsche"
        result["kindercafe"] = "Café"
        result["koffiesalon"] = "Café"
        for token in ["hofladen", "bauernladen", "hofladenverkauf"] { result[token] = "Hofladen" }
        result["vending"] = "Verkaufsautomat"
        result["souvenir"] = "Einzelhandel"
        result["souvenirs"] = "Einzelhandel"
        result["feinkost"] = "Feinkost"
        for token in ["metzgerei", "fleischerei"] { result[token] = "Metzgerei" }
        for token in ["stadtwerke"] { result[token] = "Versorgung" }
        for token in [
            "friseur", "frisor", "friseursalon", "frisorsalon", "frisoer", "frisoersalon", "barbershop",
            "barbersalon", "barbierstube", "barbiersalon", "herrenfriseur", "haarstudio", "haarsalon", "coiffeur", "coiffure",
        ] { result[token] = "Friseur" }
        for token in [
            "museum", "museums", "museen", "museo", "museos", "museu", "museus", "musee", "musees",
            "musei", "musea", "kunsthalle", "kunstsammlung", "kunstpalast", "kunstforum", "kunsthaus",
            "pinakothek", "glyptothek", "nationalgalerie", "staatsgalerie", "gemaeldegalerie",
            "gemaldegalerie", "kunstgalerie", "pinacoteca", "museumsshop",
        ] { result[token] = "Museum" }
        for token in [
            "schreibwaren", "schreibwarengeschaft", "schreibwarenhandel", "papierhandlung",
            "papierwaren", "burobedarf", "buerobedarf", "schulbedarf", "papeterie",
        ] { result[token] = "Schreibwaren" }
        for token in [
            "blumenparadies", "blumenladen", "blumenhaus", "blumengeschaft", "floristik",
            "gartencenter", "gartenmarkt", "gartnerei", "gaertnerei", "pflanzenmarkt",
        ] { result[token] = "Garten & Blumen" }
        for token in ["versicherung", "versicherungen", "rechtsschutz"] { result[token] = "Versicherung" }
        for token in [
            "stadtkasse", "stadtverwaltung", "landeshauptstadt", "hansestadt", "bundesstadt",
            "gemeindekasse", "gemeindeverwaltung", "verbandsgemeinde", "samtgemeinde",
            "kreiskasse", "kreisverwaltung", "landkreis", "finanzamt", "finanzkasse",
            "hauptzollamt", "bundeskasse", "familienkasse", "landeskasse", "oberjustizkasse",
            "amtsgericht", "kraftfahrtbundesamt",
        ] { result[token] = "Behörde" }
        for token in [
            "kita", "kitagebuhren", "kitagebuehren", "kitabeitrag", "kitabeitrage", "kitabeitraege",
            "kindergarten", "kindertagesstatte", "kindertagesstaette", "kindertagespflege",
            "kinderbetreuung", "elternbeitrag", "elternbeitrage", "elternbeitraege", "hort",
        ] { result[token] = "Kita & Betreuung" }
        return result
    }()

    private static func suffixType(_ word: String) -> String? {
        if word.hasSuffix("versicherung") || word.hasSuffix("versicherungen") { return "Versicherung" }
        if word.hasSuffix("rosterei") || word.hasSuffix("roesterei") || word.hasSuffix("rostereien") || word.hasSuffix("roestereien")
            || word.hasSuffix("kaffeeroster") || word.hasSuffix("kaffeeroester") || word.hasSuffix("roastery")
        {
            return "Rösterei"
        }
        if word.hasSuffix("museum") || word.hasSuffix("museen") || word.hasSuffix("kunsthalle") || word.hasSuffix("pinakothek") {
            return "Museum"
        }
        if word.hasSuffix("apotheke") || word.hasSuffix("apotheken") || word.hasSuffix("apothek") || word.hasSuffix("apoth")
            || word.hasSuffix("apotheek")
        {
            return "Apotheke"
        }
        if word.hasSuffix("backerei") || word.hasSuffix("baeckerei") || word.hasSuffix("backereien") || word.hasSuffix("baeckereien")
            || word.hasSuffix("backstube") || word.hasSuffix("backhaus") || word.hasSuffix("backhus") || word.hasSuffix("backshop")
            || word.hasSuffix("brothaus") || word.hasSuffix("konditorei") || word.hasSuffix("baecker")
        {
            return "Bäckerei"
        }
        return serviceSuffixType(word)
    }

    private static func serviceSuffixType(_ word: String) -> String? {
        if word.hasSuffix("barbershop") || word.hasSuffix("friseursalon") || word.hasSuffix("haarstudio") { return "Friseur" }
        if word.hasSuffix("schreibwaren") || word.hasSuffix("papeterie") { return "Schreibwaren" }
        if word.hasSuffix("gartencenter") || word.hasSuffix("blumenparadies") { return "Garten & Blumen" }
        if word.hasSuffix("kaffeebar") || word.hasSuffix("espressobar") || word.hasSuffix("kaffeehaus") { return "Café" }
        if word.hasSuffix("restaurant") { return "Restaurant" }
        if ["parkhaus", "parkplatz", "parkgarage", "tiefgarage", "parkdeck"].contains(where: { word.hasSuffix($0) }) {
            return "Parken"
        }
        if word.hasSuffix("tankstelle") || word.hasSuffix("tankstation") || word.hasSuffix("tankcenter") { return "Tankstelle" }
        return nil
    }

    // Describe the merchant, without assigning a household budget category.
    static func businessType(for name: String) -> String? {
        if let known = GermanMerchants.knownTypes[name.lowercased()] { return known }
        if let category = enrichmentTypes[name] { return category }
        if name == "Bargeldabhebung am Geldautomaten" { return "Bargeld" }
        let words = tokens(name)
        if agencyName(words) != nil { return "Behörde" }
        for (index, word) in words.enumerated() {
            if let type = phraseType(words, at: index) { return type }
            if let type = wordTypes[word] ?? suffixType(word) { return type }
        }
        return contextualType(name, words: words)
    }

    private static func phraseType(_ words: [String], at index: Int) -> String? {
        let word = words[index]
        if index + 1 < words.count {
            let next = words[index + 1]
            if ["barber", "barbers", "barbier"].contains(word), ["shop", "salon", "studio"].contains(next) { return "Friseur" }
            if ["kaffee", "espresso"].contains(word), next == "bar" { return "Café" }
            if word == "garten", next == "center" { return "Garten & Blumen" }
            if ["buro", "buero", "schul"].contains(word), next == "bedarf" { return "Schreibwaren" }
        }
        if ["coffee", "kaffee"].contains(word), index + 1 < words.count,
            ["roaster", "roasters", "roastery"].contains(words[index + 1])
        {
            return "Rösterei"
        }
        if word == "coffee", index + 1 < words.count,
            ["lab", "shop", "house", "bar"].contains(words[index + 1])
        {
            return "Café"
        }
        return placePhraseType(words, at: index)
    }

    private static func placePhraseType(_ words: [String], at index: Int) -> String? {
        let word = words[index]
        if word == "easy", words.dropFirst(index + 1).first == "park" { return "Parken" }
        if word == "bio", words.dropFirst(index + 1).first == "markt" { return "Supermarkt" }
        if word == "super", index + 1 < words.count,
            ["markt", "market", "mercado", "mercat"].contains(words[index + 1])
        {
            return "Supermarkt"
        }
        if word == "forn", index + 2 < words.count, words[index + 1] == "de", words[index + 2] == "pa" {
            return "Bäckerei"
        }
        if word == "horno", index + 2 < words.count, words[index + 1] == "de", words[index + 2] == "pan" {
            return "Bäckerei"
        }
        return nil
    }

    private static func contextualType(_ name: String, words: [String]) -> String? {
        // Preserve the distinction between burger restaurants and German “Bürger”.
        if words.count > 1, let last = transliteratedTokens(name).last, ["burger", "burgers"].contains(last) {
            return "Restaurant"
        }
        if let first = words.first, ["stadt", "gemeinde", "kreis"].contains(first), words.count >= 2 {
            return "Behörde"
        }
        return nil
    }

    private static func insuranceDescriptor(_ text: String) -> Bool {
        let suffixes = [
            "krankenvers", "haftpflichtvers", "lebensvers", "unfallvers", "hausratvers",
            "rechtsschutzvers", "reisevers", "kfzvers", "pflegevers", "gebaudevers", "gebaeudevers",
        ]
        return tokens(text).contains { word in
            suffixes.contains(where: { word.hasSuffix($0) })
        }
    }

    private static let bookingHeadings: Set<String> = [
        "basislastschrift", "dauerauftrag", "zahlungseingang", "gutschrift", "sepa gutschrift", "uberweisung",
        "eingang echtzeitubw", "kartenzahlung", "kartenzahlung fw", "kartenzahlung onl",
    ]

    static func businessType(for booking: DKBBooking, merchantName: String?) -> String? {
        let fields = booking.details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        let heading = fields.first.map { tokens(String($0)).prefix(2).joined(separator: " ") } ?? ""
        // Monthly statements prepend a booking heading. Exports start with the counterparty.
        // Keep location suffixes and transfer notes out of the generic keyword lookup.
        let party = fields.dropFirst(bookingHeadings.contains(heading) ? 1 : 0).first
        let baseType =
            merchantName.flatMap(businessType(for:))
            ?? party.flatMap {
                businessType(for: String($0.prefix { $0 != "/" }))
            }
        if baseType == nil, heading == "basislastschrift", let party = fields.dropFirst().first,
            insuranceDescriptor(String(party))
        {
            return "Versicherung"
        }
        let isPersonalTransfer = heading == "uberweisung" || heading == "eingang echtzeitubw"
        if baseType == nil || baseType == "Behörde" {
            let purposeText = fields.dropFirst().joined(separator: " ")
            let purposeWords = tokens(purposeText)
            if !isPersonalTransfer || baseType == "Behörde" {
                if purposeWords.contains(where: { isChildcareWord($0) }) {
                    return "Kita & Betreuung"
                }
            }
            if baseType == "Behörde" {
                if purposeWords.contains(where: { isTaxWord($0) }) {
                    return "Steuern"
                }
                if purposeWords.contains(where: { isUtilityFeeWord($0) }) {
                    return "Versorgung"
                }
            }
        }
        return baseType
    }

    private static func isChildcareWord(_ word: String) -> Bool {
        if [
            "kita", "kitagebuhr", "kitagebuhren", "kitagebuehr", "kitagebuehren",
            "kitabeitrag", "kitabeitrage", "kitabeitraege", "kitaverpflegung", "kitaessen",
            "kindergarten", "kindergartengebuhr", "kindergartengebuhren",
            "kindertagesstatte", "kindertagesstaette", "kindertagespflege",
            "kinderbetreuung", "elternbeitrag", "elternbeitrage", "elternbeitraege",
            "hortgebuhr", "hortgebuhren", "schulbetreuung", "ganztagsbetreuung",
        ].contains(word) {
            return true
        }
        return word.hasPrefix("kitagebuhr") || word.hasPrefix("kitabeitrag")
            || word.hasPrefix("kindergarten") || word.hasPrefix("elternbeitrag")
            || word.hasPrefix("kinderbetreuung")
    }

    private static func isTaxWord(_ word: String) -> Bool {
        [
            "grundsteuer", "hundesteuer", "kfzsteuer", "kraftfahrzeugsteuer",
            "einkommensteuer", "kirchensteuer", "gewerbesteuer", "steuerbescheid",
        ].contains(word)
    }

    private static func isUtilityFeeWord(_ word: String) -> Bool {
        word.hasPrefix("abfallgebuhr") || word.hasPrefix("mullgebuhr") || word.hasPrefix("muellgebuhr")
            || word.hasPrefix("mullabfuhr") || word.hasPrefix("muellabfuhr")
            || word.hasPrefix("abwasser") || word.hasPrefix("wassergebuhr")
            || word.hasPrefix("strassenreinigung")
    }

    static func displayName(for booking: DKBBooking) -> String? {
        let fields = booking.details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        let heading = fields.first.map { tokens(String($0)).joined(separator: " ") } ?? ""
        if booking.cents < 0 {
            let card = heading.hasPrefix("kartenzahlung")
            let descriptor = card && fields.count > 1 ? tokens(String(fields[1])).joined(separator: " ") : heading
            let words = descriptor.split(separator: " ")
            let atm =
                words.contains("geldautomat") || words.contains("geldautomaten") || descriptor.hasPrefix("atm ") || descriptor == "atm"
                || descriptor.hasPrefix("cash withdrawal") || descriptor.hasPrefix("bargeldabhebung")
            if atm && !descriptor.contains("gebuhr") && !descriptor.contains("entgelt") {
                return "Bargeldabhebung am Geldautomaten"
            }
        }
        return name(in: booking.details)
    }

    private static let stationBrands = [
        "star": "star Tankstelle", "jet": "JET", "hem": "HEM Tankstelle",
        "avia": "AVIA", "bft": "BFT Tankstelle", "q1": "Q1 Energie", "omv": "OMV Tankstelle",
    ]

    private static let stationCities: Set<String> = [
        "ratingen", "dusseldorf", "mettmann", "hilden", "wuppertal", "solingen", "neuss",
        "langenfeld", "velbert", "kaarst", "leverkusen", "dormagen", "wulfrath", "mors",
        "duisburg", "krefeld", "mulheim", "monchengladbach", "essen", "oberhausen",
        "koln", "bonn", "aachen", "dortmund", "bochum", "gelsenkirchen", "bielefeld",
        "munster", "hagen", "remscheid", "herne", "duren", "siegen", "hamm",
    ]

    private static func ambiguousName(_ words: [String], type: String) -> String? {
        if let first = words.first, ["netto", "norma", "spar"].contains(first),
            type.hasPrefix("kartenzahlung") || words.count == 1 || words[1].allSatisfy(\.isNumber)
        {
            return first == "netto" ? "Netto" : first.uppercased()
        }
        // A city or station number disambiguates short brands from ordinary words.
        if let brand = words.first, let station = stationBrands[brand], words.count > 1 {
            let qualifier = words[1]
            let city = qualifier.replacingOccurrences(of: "ue", with: "u")
                .replacingOccurrences(of: "oe", with: "o")
            if ["tankstelle", "tankstellen", "tankstation", "tanke", "tank", "ts"].contains(qualifier)
                || stationCities.contains(city)
                || qualifier.wholeMatch(of: #/[0-9]{3,6}/#) != nil
            {
                return station
            }
        }
        if let first = words.first, ["muller", "mueller"].contains(first) {
            let branch = words.dropFirst().first
            let hasStoreNumber = words.dropFirst().prefix(2).contains {
                $0.wholeMatch(of: #/[0-9]{3,6}/#) != nil
            }
            if (type.hasPrefix("kartenzahlung") && (branch == nil || hasStoreNumber))
                || branch?.wholeMatch(of: #/(?:fil)?[0-9]{2,}/#) != nil
            {
                return "Müller"
            }
        }
        // TOTAL is also a receipt label. Require a merchant position or station number.
        if let first = words.first, first == "total" || first.wholeMatch(of: #/total[0-9]+/#) != nil {
            if words.count == 1 || type.hasPrefix("kartenzahlung") || first != "total" || words[1].allSatisfy(\.isNumber) {
                return "TotalEnergies"
            }
        }
        return nil
    }

    // Short terminal labels are ambiguous outside their registered city.
    private static func sumUpName(_ field: Substring) -> String? {
        let parts = field.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        let label = tokens(String(parts[0])).dropFirst().joined(separator: " ")
        let city = tokens(String(parts[1])).first?.replacingOccurrences(of: "ue", with: "u")
            .replacingOccurrences(of: "oe", with: "o")
        guard let city else { return nil }
        if city == "essen", label.wholeMatch(of: #/malu(?: m[a-z0-9]{7})?/#) != nil { return "MALU" }
        return sumUpBrands[city]?[label]
    }

    private static let sumUpBrands: [String: [String: String]] = {
        let gladbach = ["action house": "Action House"]
        return [
            "dusseldorf": [
                "break dance": "Bruch Break Dance",
                "simons brotkor": "Simons Brotkörbchen",
                "simons brotkorbc": "Simons Brotkörbchen",
                "simons brotkorbchen": "Simons Brotkörbchen",
                "die kaffee priv": "Die Kaffee Privatrösterei",
                "die kaffee privatrosterei": "Die Kaffee Privatrösterei",
                "haiky asian foo": "Haiky Asian Food",
                "haiky asian food": "Haiky Asian Food",
            ],
            "monchengladba": gladbach, "monchengladbach": gladbach,
            "mettmann": ["kinderleicht": "Kinderleicht Mettmann"],
            "ratingen": [
                "brotkorb": "Bäckerei Brotkorb",
                "siam orchidee th": "Siam-Orchidee Thai-Massage",
                "siam orchidee thai": "Siam-Orchidee Thai-Massage",
                "siam orchidee": "Siam-Orchidee Thai-Massage",
                "teamore": "teAmore",
            ],
            "velbert": ["cafe alma am ma": "Café Alma am Mariendom", "cafe alma am mariendom": "Café Alma am Mariendom"],
            "aachen": ["shiraz": "Shiraz Restaurant"],
            "mulheim": [
                "stadtdienste w": "Stadtdienste Windhagen",
                "stadtdienste win": "Stadtdienste Windhagen",
                "stadtdienste windhagen": "Stadtdienste Windhagen",
            ],
        ]
    }()

    private static let localNames: [String: [String: String]] = {
        var index = [String: [String: String]]()
        for brand in GermanMerchants.localBrands {
            for alias in brand.aliases.split(separator: "|") {
                index[brand.city, default: [:]][String(alias)] = brand.name
            }
        }
        return index
    }()

    private static func localCardName(_ party: Substring) -> String? {
        let fields = party.split(separator: "/", omittingEmptySubsequences: false)
        guard fields.count >= 2 else { return nil }
        let city = tokens(String(fields[1])).joined(separator: " ")
            .replacingOccurrences(of: "duesseldorf", with: "dusseldorf")
            .replacingOccurrences(of: "moenchengladb", with: "monchengladb")
        var label = tokens(String(fields[0]))[...]
        if let first = label.first, ["spc", "ccv", "sq"].contains(first) { label = label.dropFirst() }
        let key = label.filter { !$0.allSatisfy(\.isNumber) }.joined(separator: " ")
        if city == "dusseldorf", key == "mueller duesseldorf e",
            label.contains(where: { $0.allSatisfy(\.isNumber) })
        {
            return "Müller"
        }
        return localNames[city]?[key]
    }

    private static func visaName(_ words: [String]) -> String? {
        if words == ["oxfam"] { return "Oxfam" }
        if words.starts(with: ["ziib", "vending", "automat"]) { return "ZIIB Vending" }
        if words == ["hering", "sanikonzept"] { return "HERING Sanikonzept" }
        if words == ["sparkasse"] { return "Sparkasse" }
        if words == ["commerzbank"] { return "Commerzbank" }
        if words == ["action"] { return "Action" }
        if words == ["dhl"] { return "DHL" }
        if words == ["dunkin"] { return "Dunkin Donuts" }
        if ["mueller", "muller"].contains(words.first ?? ""), words.count >= 3,
            words[1].allSatisfy(\.isLetter), words[2].wholeMatch(of: #/[0-9]{3,6}/#) != nil
        {
            return "Müller"
        }
        if words.starts(with: ["palma", "de", "mallorca", "aquar"]) { return "Palma Aquarium" }
        return nil
    }

    private static func contextualName(_ words: [String], card: Bool) -> String? {
        // Geuther is also a surname. Require a commercial descriptor.
        if words == ["geuther", "paypal"] || words.starts(with: ["paypal", "geuther"]) || words.starts(with: ["geuther", "gmbh"])
            || words.starts(with: ["geuther", "kindermobel"]) || (words == ["geuther"] && card)
        {
            return "Geuther"
        }
        // SumUp truncates the registered business name before the location.
        if words.starts(with: ["sumup", "harry", "bruchs", "sch"]) || words.starts(with: ["harry", "bruchs", "schwarzwaldchristel"]) {
            return "Harry Bruch’s Schwarzwaldchristel"
        }
        if words.starts(with: ["westdeutscher", "rundfunk"]) { return "Westdeutscher Rundfunk" }
        if words == ["apple", "service", "paypal"] { return "Apple" }
        if words == ["logpayfinan", "paypal"] { return "LogPay" }
        return nil
    }

    static func name(in details: String) -> String? {
        // PDF starts with a booking type. CSV separates counterparty and purpose with a middle dot.
        let fields = details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        guard let first = fields.first else { return nil }
        let type = tokens(String(first)).prefix(2).joined(separator: " ")
        let candidates = fields.dropFirst(bookingHeadings.contains(type) ? 1 : 0)
        guard let party = candidates.first else { return nil }
        let words = tokens(String(party))
        if words.first == "sumup", let merchant = sumUpName(party) { return merchant }
        let visa = isVisaExport(fields)
        if visa || type.hasPrefix("kartenzahlung"), let local = localCardName(party) { return local }
        if visa, let bankLabel = visaName(words) { return bankLabel }
        if let known = contextualName(words, card: visa || type.hasPrefix("kartenzahlung")) { return known }
        if let agency = agencyName(words) { return agency }
        if let special = ambiguousName(words, type: type) { return special }
        let transliterated = transliteratedTokens(String(party))
        if let match = match(transliterated) ?? match(words) { return match }
        func additionalMatch() -> String? {
            if isStandaloneApple(words, card: type.hasPrefix("kartenzahlung")) { return "Apple" }
            if isStandaloneGoogle(words, card: type.hasPrefix("kartenzahlung")) { return "Google" }
            if type.hasPrefix("kartenzahlung"), let first = transliterated.first {
                let base = String(first.prefix(while: \.isLetter))
                if base.count >= 4, first.dropFirst(base.count).allSatisfy(\.isNumber),
                    let bakery = cardOnlyBakeries[base]
                {
                    return bakery
                }
            }
            // Only look beyond the counterparty for payment processors.
            if let firstWord = words.first, ["paypal", "klarna", "mollie", "sumup", "adyen", "stripe", "buckaroo"].contains(firstWord) {
                let joined = candidates.dropFirst().prefix(3).joined(separator: " ")
                let processorWords = tokens(joined)
                if let name = match(transliteratedTokens(joined), limit: 24) ?? match(processorWords, limit: 24) {
                    return name
                }
                if isProcessorApple(processorWords) { return "Apple" }
                if isProcessorGoogle(processorWords) { return "Google" }
            }
            return nil
        }
        if let additional = additionalMatch() { return additional }
        return fallbackName(party, type: type)
    }

    private static func fallbackName(_ party: Substring, type: String) -> String? {
        // Umsatzexport rows start directly with the merchant, without a booking heading.
        if String(party).firstMatch(of: #/(?i)^bio[ .-]*markt[0-9]*\b/#) != nil { return "BioMarkt" }
        // Preserve the name of local businesses without maintaining a directory of branches.
        let business = party.prefix { !"/·*".contains($0) }
            .replacingOccurrences(of: ".", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        if let name = business.firstMatch(
            of:
                #/(?i)^(stadtwerke [\p{L}-]+|[\p{L}-]+[- ]apotheken?|[\p{L}-]+apotheken?|[\p{L}-]+[- ]apothe?k?|apotheken? (?:(?:am|im|an|in|zum|zur|bei|beim|auf|vor) (?:der |dem |den )?)?[\p{L}-]+|farmacia [\p{L}-]+(?: [\p{L}-]+)?|(?:land|hof|fein|stadt|meister|bio|vollkorn|dorf|holzofen|steinofen)?b(?:ä|ae|a)ckerei(?:en)? [\p{L}-]+|[\p{L}-]+[- ](?:land|hof|fein|stadt|meister|bio)?b(?:ä|ae|a)ckerei|(?:konditorei|backstube|backhaus|brotmanufaktur|brothaus) [\p{L}-]+|[\p{L}-]+[- ](?:konditorei|backstube|backhaus)|(?:kaffee|privat|espresso|bio|spezialit(?:ä|ae|a)ten)?r(?:ö|oe|o)sterei(?:en)? [\p{L}-]+|[\p{L}-]+[- ](?:kaffee|privat|espresso)?r(?:ö|oe|o)sterei|[\p{L}-]+(?:kaffee)?r(?:ö|oe|o)sterei|(?:[\p{L}-]+)?museum(?: [\p{L}-]+)?|(?:museum|museo|museu|mus[eé]e|kunsthalle|kunstsammlung) [\p{L}-]+(?: [\p{L}-]+)?)\b/#
        ) {
            return String(name.1).localizedCapitalized
        }
        if let authority = publicAuthorityName(in: business) {
            return authority
        }
        if type.hasPrefix("kartenzahlung"),
            let name = business.firstMatch(of: #/(?i)^(?:(?:ihr|dein) )?b(?:ä|ae|a)cker [\p{L}-]+\b/#)
        {
            return String(name.0).localizedCapitalized
        }
        guard !bookingHeadings.contains(type) || type.hasPrefix("kartenzahlung") || type == "basislastschrift" else { return nil }
        return enrichedName(String(party))
    }

    private static let enrichmentTypes = Dictionary(
        uniqueKeysWithValues:
            OpenEnrichment.rules.filter { !$0.type.isEmpty }.map { ($0.name, $0.type) })

    private static let enrichmentPatterns: [(String, NSRegularExpression)] =
        OpenEnrichment.rules.compactMap { rule in
            let pattern = rule.pattern
            // Restrict upstream substring patterns to the start of a complete descriptor token.
            guard
                let regex = try? NSRegularExpression(
                    pattern: #"^(?:\#(pattern))(?![\p{L}\p{N}])"#, options: .caseInsensitive
                )
            else { return nil }
            return (rule.name, regex)
        }

    private static func enrichedName(_ party: String) -> String? {
        // Only strip a processor with its expected separator, within the same field.
        let text = String(party.trimmingCharacters(in: .whitespaces).prefix(160))
            .replacingOccurrences(
                of: #"(?i)^(?:(?:SUMUP|SMP|SQ|LSP|LIGHTSPEED|3CPAYMENT|PAYPAL|PP|SP|CKO|VIVA) *\*|LS +|VISA *-) *"#,
                with: "", options: .regularExpression
            )
        let range = NSRange(text.startIndex..., in: text)
        var best: (name: String, length: Int)?
        for (name, regex) in enrichmentPatterns {
            let match = regex.rangeOfFirstMatch(in: text, options: .anchored, range: range)
            if match.length > (best?.length ?? 0) { best = (name, match.length) }
        }
        return best?.name
    }

    private static let nonMunicipalityFollowers: Set<String> = [
        "apotheke", "apoth", "hotel", "cafe", "backerei", "baeckerei", "museum",
        "galerie", "markt", "park", "kiosk", "imbiss", "grill", "pizza", "pizzeria",
        "restaurant", "bar", "pub", "shop", "center", "passage", "haus", "halle",
        "theater", "kino", "bad", "quelle", "werke", "versicherung",
    ]

    private static let agencies: [String: String] = [
        "jobcenter": "Jobcenter", "job center": "Jobcenter",
        "deutsche rentenversicherung": "Deutsche Rentenversicherung",
        "bundesverwaltungsamt": "Bundesverwaltungsamt",
        "bundeszentralamt fur steuern": "Bundeszentralamt für Steuern",
        "bundeszentralamt fuer steuern": "Bundeszentralamt für Steuern",
        "landesamt fur besoldung und versorgung": "Landesamt für Besoldung und Versorgung",
        "landesamt fuer besoldung und versorgung": "Landesamt für Besoldung und Versorgung",
        "landesjustizkasse": "Landesjustizkasse", "justizkasse": "Justizkasse",
        "sozialamt": "Sozialamt", "jugendamt": "Jugendamt",
        "wohngeldstelle": "Wohngeldstelle", "elterngeldstelle": "Elterngeldstelle",
    ]

    private static func agencyName(_ words: [String]) -> String? {
        let party = words.prefix(8).joined(separator: " ")
        if let agency = party.prefixMatch(of: #/^(bundesagentur|bundes agentur|agentur|bundesag|ag) (?:fur|fuer|f) arbeit\b/#) {
            let suffix = party[agency.range.upperBound...].trimmingCharacters(in: .whitespaces)
            if suffix.hasPrefix("familienkasse") || suffix.hasPrefix("familienk ") { return "Familienkasse" }
            return agency.1.hasPrefix("bundes") ? "Bundesagentur für Arbeit" : "Agentur für Arbeit"
        }
        if party.hasPrefix("ba familienkasse") { return "Familienkasse" }
        for length in (1...5).reversed() where length <= words.count {
            if let name = agencies[words.prefix(length).joined(separator: " ")] { return name }
        }
        return nil
    }

    private static func publicAuthorityName(in business: String) -> String? {
        if let match = business.firstMatch(
            of:
                #/(?i)^(stadtkasse|stadtverwaltung|landeshauptstadt|hansestadt|bundesstadt|gemeindekasse|gemeindeverwaltung|verbandsgemeinde|samtgemeinde|kreiskasse|kreisverwaltung|landkreis|finanzamt|finanzkasse|hauptzollamt|amtsgericht) ([\p{L}-]+)\b/#
        ) {
            return "\(match.1) \(match.2)".localizedCapitalized
        }
        if let match = business.firstMatch(of: #/(?i)^(bundeskasse|familienkasse|landeskasse|oberjustizkasse)\b/#) {
            return String(match.1).localizedCapitalized
        }
        if let match = business.firstMatch(of: #/(?i)^(stadt|gemeinde|kreis) ([\p{L}-]+)\b/#) {
            let follower = tokens(String(match.2)).first ?? ""
            guard !follower.isEmpty, !nonMunicipalityFollowers.contains(follower) else { return nil }
            return "\(match.1) \(match.2)".localizedCapitalized
        }
        return nil
    }

    private static let appleNonMerchantFollowers = Set(["pay", "pie", "cider", "tree", "cafe", "bar", "hotel", "farm", "market", "markt"])

    private static func isStandaloneApple(_ words: [String], card: Bool) -> Bool {
        guard let first = words.first else { return false }
        let rest: ArraySlice<String>
        if first == "apple", card || words.count == 1 || words[1].wholeMatch(of: #/r[0-9]{2,4}/#) != nil {
            rest = words.dropFirst()
        } else if ["paypal", "klarna", "adyen", "stripe"].contains(first), words.dropFirst().first == "apple" {
            rest = words.dropFirst(2)
        } else {
            return false
        }
        if let next = rest.first, appleNonMerchantFollowers.contains(next) { return false }
        return true
    }

    private static func isProcessorApple(_ words: [String]) -> Bool {
        for (index, word) in words.prefix(24).enumerated() where word == "apple" {
            let next = index + 1 < words.count ? words[index + 1] : nil
            if let next, appleNonMerchantFollowers.contains(next) { continue }
            let previous = index > 0 ? words[index - 1] : nil
            if index == 0 || previous == "bei" || previous == "an" || previous == "pp" {
                return true
            }
        }
        return false
    }

    private static func isStandaloneGoogle(_ words: [String], card: Bool) -> Bool {
        guard let first = words.first else { return false }
        let rest: ArraySlice<String>
        if first == "google", card || words.count == 1 {
            rest = words.dropFirst()
        } else if ["paypal", "klarna", "adyen", "stripe"].contains(first), words.dropFirst().first == "google" {
            rest = words.dropFirst(2)
        } else {
            return false
        }
        return rest.first != "pay"
    }

    private static func isProcessorGoogle(_ words: [String]) -> Bool {
        for (index, word) in words.prefix(24).enumerated() where word == "google" {
            let next = index + 1 < words.count ? words[index + 1] : nil
            if next == "pay" { continue }
            let previous = index > 0 ? words[index - 1] : nil
            if index == 0 || previous == "bei" || previous == "an" || previous == "pp" {
                return true
            }
        }
        return false
    }

    private static func match(_ words: [String], limit: Int = 8) -> String? {
        for index in words.indices.prefix(limit) {
            let tail = words[index...]
            for length in stride(from: min(4, tail.count), through: 1, by: -1) {
                let key = tail.prefix(length).joined(separator: " ")
                if let name = aliases[key] ?? catalog[key] { return name }
            }
            let word = words[index]
            if word.contains("rossmann") || word.hasPrefix("dirkrossman") { return "Rossmann" }
            let base = word.prefix(while: \.isLetter)
            if base.count >= 4, base.count < word.count, word.dropFirst(base.count).allSatisfy(\.isNumber),
                let name = aliases[String(base)] ?? catalog[String(base)]
            {
                return name
            }
        }
        // Allow one typo only in long, distinctive names and reject ambiguous matches.
        guard let first = words.first, (8...20).contains(first.count), first.allSatisfy(\.isLetter) else { return nil }
        let matches = Set(
            aliases.compactMap { key, name -> String? in
                guard key.count >= 8, !key.contains(" "), key.first == first.first,
                    abs(key.count - first.count) <= 1
                else { return nil }
                let cost = first.difference(from: key).count
                return cost <= (key.count == first.count ? 2 : 1) ? name : nil
            })
        return matches.count == 1 ? matches.first : nil
    }
}

extension MerchantDetector {
    static func counterparty(_ details: String) -> String {
        let fields = details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        let heading = fields.first.map { tokens(String($0)).prefix(2).joined(separator: " ") } ?? ""
        let field = fields.dropFirst(bookingHeadings.contains(heading) ? 1 : 0).first ?? ""
        return String(field.prefix { $0 != "/" }).trimmingCharacters(in: .whitespaces)
    }

    static let identityIndex: MerchantIndex = {
        var pairs = merchants.flatMap { name, aliases in
            ([name] + aliases).map { ($0, name) }
        }
        for group in GermanMerchants.groups {
            for name in group.names.split(separator: "|") {
                pairs.append((String(name), String(name)))
            }
        }
        return MerchantIndex(pairs)
    }()
}

// Sparse character TF-IDF. Each posting contains a normalized catalog weight.
struct MerchantIndex: Sendable {
    private var postings: [String: [(Int, Double)]] = [:]
    private var idf: [String: Double] = [:]
    private var entries: [(String, String?)] = []

    static func clean(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ß", with: "ss")
            .decomposedStringWithCompatibilityMapping.filter { $0.isASCII && $0.isLetter }
    }

    private static func grams(_ text: String) -> [String: Double] {
        let chars = Array(text)
        var counts: [String: Double] = [:]
        for n in 2...5 where chars.count >= n {
            for i in 0...(chars.count - n) {
                counts[String(chars[i..<(i + n)]), default: 0] += 1
            }
        }
        return counts
    }

    init(_ pairs: [(String, String)]) {
        var names: [String: Set<String>] = [:]
        for (alias, name) in pairs {
            let key = Self.clean(alias)
            if key.count >= 3 { names[key, default: []].insert(name) }
        }
        entries = names.keys.sorted().map { ($0, names[$0]?.count == 1 ? names[$0]?.first : nil) }
        let documents = entries.map { Self.grams($0.0) }
        for document in documents {
            for gram in document.keys { idf[gram, default: 0] += 1 }
        }
        let total = Double(entries.count + 1)
        idf = idf.mapValues { log(total / ($0 + 1)) + 1 }
        for (i, document) in documents.enumerated() {
            for (gram, weight) in vector(document) { postings[gram, default: []].append((i, weight)) }
        }
    }

    private func vector(_ counts: [String: Double]) -> [String: Double] {
        var weights: [String: Double] = [:]
        var sum = 0.0
        for (gram, count) in counts {
            guard let factor = idf[gram] else { continue }
            let weight = count * factor
            weights[gram] = weight
            sum += weight * weight
        }
        let length = sqrt(sum)
        return weights.mapValues { $0 / length }
    }

    func match(_ text: String) -> String? { scoredMatch(text)?.name }

    func scoredMatch(_ text: String) -> (name: String, similarity: Double)? {
        let key = Self.clean(text)
        guard (3...85).contains(key.count) else { return nil }
        guard !entries.isEmpty else { return nil }
        let query = Self.grams(key)
        // Rare personal examples can otherwise score 1.0 from a single shared bigram.
        guard query.keys.filter({ idf[$0] != nil }).count * 2 >= query.count else { return nil }
        var scores: [Int: Double] = [:]
        for (gram, weight) in vector(query) {
            for (i, factor) in postings[gram] ?? [] { scores[i, default: 0] += weight * factor }
        }
        guard let best = scores.max(by: { $0.value < $1.value }), best.value >= 0.75,
            let name = entries[best.key].1
        else { return nil }
        let alias = entries[best.key].0
        let ratio = Double(alias.count) / Double(key.count)
        guard (0.65...1.4).contains(ratio), key.count >= 6 || alias == key,
            !scores.contains(where: { entries[$0.key].1 != name && best.value - $0.value < 0.15 })
        else { return nil }
        return (name, min(1, best.value))
    }
}
