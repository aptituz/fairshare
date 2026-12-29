// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum GermanMerchants {
    // Match distinctive names literally, including punctuation-separated and joined spellings.
    // Generic names require additional business context.
    static let groups: [(type: String, names: String)] = [
        ("Supermarkt", "Albert Heijn|Akzenta"),
        ("Versicherung", "InterRisk"),
        ("Unterkunft", "EuroParcs|Mercure|Fergus Style"),
        ("Freizeit", "ATG Entertainment|Monkey Town|Palma Aquarium|ZooParc Overloon|Burgers’ Zoo"),
        ("Einzelhandel", "ALE-HOP|Dille & Kamille|Photo Porst"),
        ("Babybedarf", "baby-walz|babymarkt|Baby Kochs|Qookie"),
        ("Elektronik", "Johann Wittmer|Electropapa"),
        ("Digitaldienste", "Buhl Data Service"),
        ("Streaming", "Vimeo"),
        ("Sportgeschäft", "Bergzeit"),
        ("Onlinehandel", "momox|Ersatzteilshop"),
        ("Restaurant", "Aramark|Bob & Mary"),
        ("Finanzdienstleistung", "LogPay"),
        ("Freizeit", "Ferrocarril de Sóller|Harry Bruch’s Schwarzwaldchristel"),
        ("Feinkost", "Exotica Feinkost"),
        (
            "Supermarkt",
            "Mercadona|Carrefour|Eroski|HiperDino|Alcampo|Eurospar|Interspar|Marktkauf|Globus Markthalle|K+K Markt|Konsum Leipzig|HIT Markt|Combi Verbrauchermarkt|famila|nahkauf|E center|Norma Filiale|NP Markt|Netto Marken-Discount"
        ),
        ("Getränkehandel", "Trinkgut|Getränke Hoffmann|Getränke Quelle|FRISTO|Hol ab Getränkemarkt"),
        (
            "Supermarkt",
            "Bio Company|basic Biomarkt|Naturgut|VollCorner|SuperBioMarkt|Eismann|bofrost|Knuspr|Flink SE|Bringmeister|Motatos|METRO Deutschland|Selgros"
        ),
        ("Drogerie", "BUDNI"),
        ("Kosmetik", "Rituals|Marionnaud|Yves Rocher"),
        (
            "Apotheke",
            "Shop Apotheke|Redcare Pharmacy|DocMorris|Medpex|Aponeo|Sanicare|Zur Rose|Zur Rose Apotheke|Apotal|Bad Apotheke|Apodiscounter|MyCare|Medikamente per Klick|Apo.com|Aliva Apotheke|Apo-Rot|Volksversand|Disapo|eurapon|Juvalis|Besamex|Pharmeo|Vitalsana|Europa Apotheek|IhreApotheken|easyApotheke|MAXMO Apotheke|Linda Apotheke|Medicon Apotheke|SaniPlus Apotheke|gesundleben Apotheke|Alphega Apotheke|mea Apotheke|Guten Tag Apotheke|ApoLife"
        ),
        ("Optiker", "Fielmann|Apollo Optik|Mister Spex|eyes + more"),
        ("Hörakustik", "Kind Hörgeräte|Amplifon"),
        ("Tierarzt", "TIERARZTPLUS"),
        ("Tierbedarf", "Das Futterhaus|Zooplus|ZooRoyal|Kölle Zoo"),
        (
            "Mode",
            "H&M|C&A|Peek & Cloppenburg|Breuninger|Galeria Kaufhof|Karstadt|Woolworth|Ernsting's family|KiK Textilien|Takko|NKD|New Yorker|Primark|Zara|Bershka|Stradivarius|Uniqlo|s.Oliver|Tom Tailor|Esprit|Jack & Jones|ONLY Stores|Vero Moda|Bonprix|About You|BestSecret|Lascana|Tamaris|Görtz|Snipes|Foot Locker|Intersport|SportScheck|Globetrotter|Engelhorn|Adidas|Nike Store|Puma Store|Lululemon|Mango Deutschland|TK Maxx"
        ),
        ("Babybedarf", "BabyOne|JAKO-O"),
        (
            "Einrichtung",
            "JYSK|Möbel Höffner|XXXLutz|Mömax|Poco Einrichtungsmärkte|porta Möbel|ROLLER Möbel|Möbel Kraft|Segmüller|Westwing|Wayfair|home24|Søstrene Grene|DEPOT Handels|Butlers"
        ),
        ("Einzelhandel", "Tedi|EuroShop|Nanu Nana|Flying Tiger"),
        ("Kinderbedarf", "Lolle & Bolle|Klebekerlchen"),
        ("Secondhand", "Rock und Rolli"),
        ("Spielwaren", "Kinder-Klassiker|Smyths Toys|Spielwaren Vedes|LEGO Store|Ravensburger"),
        ("Buchhandlung", "Hugendubel|Mayersche|Weltbild|Bücher.de"),
        ("Bastelbedarf", "idee Creativmarkt|Modulor"),
        ("Baumarkt", "Globus Baumarkt|hagebaumarkt|Hellweg Baumarkt|Bauking|BayWa|Würth|Screwfix"),
        ("Schreibwaren", "McPaper|PapierFischer|Papier Liebl|office discount|büroshop24|OTTO Office|Bürobedarf Thüringen"),
        ("Friseur", "Frisör Klier|HairExpress|Super Cut|Ryf Coiffure"),
        ("Garten & Blumen", "Schley’s Blumenparadies|Blumen Risse|Pflanzen Breuer|Gartencenter Augsburg|Pflanzen Mauk|Blume Ideal"),
        ("Garten & Blumen", "Dehner|Pflanzen Kölle|Blume 2000|Fleurop|GartenXXL"),
        (
            "Elektronik",
            "Conrad Electronic|Cyberport|Notebooksbilliger|Alternate GmbH|Mindfactory|Coolblue|Computeruniverse|Gravis|Expert Elektronik|Euronics|Reichelt Elektronik|refurbed|Back Market|Galaxus|Digitec|Caseking|Proshop|Arlt Computer|CSL Computer|Jacob Elektronik|Expert Technomarkt|Expert Klein|Expert Bening|Expert Gröblinghoff"
        ),
        ("Onlinehandel", "Kleinanzeigen|Vinted|Etsy|Temu|AliExpress|Shein|Limango"),
        (
            "Bäckerei",
            "BackWerk|Back-Werk|Kamps|Kamps Backstube|Ditsch|Le Crobag|BackFactory|Back-Factory|Zeit für Brot|Wiener Feinbäcker|Hofpfisterei|Ludwig Stocker Hofpfisterei|Schäfer's|Schäfer Dein Bäcker|Meisterbäckerei Steinecke|Bäckerei von Allwörden|Dallmeyers Backhus|Backstube Wünsche|Junge Die Bäckerei|K&U Bäckerei|Landbäckerei Ihle|Bäcker Görtz|Bäckerei Görtz|Der Beck|Sehne Backwaren|Die Lohners|Achim Lohner|Sternenbäck|BeckaBeck|Dat Backhus|Schanzenbäckerei|Braaker Mühle|Lila Bäcker|BackBord|Bäckerei Nur Hier|Landbäckerei Sommer|Lechtermann Pollmeier|pappert's|Backhaus Dries|Backhaus Heislitz|Barbarossa Bäckerei|Rischart|Max Rischart's Backhaus|Höflinger Müller|Bäcker Bachmeier"
        ),
        (
            "Bäckerei",
            "Bäckerei Büsch|Bäckerei Terbuyken|Bäckerei Schollin|Bäckerei Hinkel|Bäckerei Oehme|Ihr Bäcker Schüren|Bäcker Schüren|Bäckerei Schüren|Bäckerei Puppe|Bäckerei Behmer|Bäckerei Müllejans|Bäckerei Pass|Bäckerei Bulle|Bulle Bäckerei|Bäckerei Busch|Bäckerei Merzenich|Bäckerei Oebel|Bäckerei Stinges|Bäckerei Hoenen|Bäckerei Schneider|Bäckerei Kraus|Nelles Backmanufaktur|Bäckerei Gilgen's|Klein's Backstube|Bäckerei Balkhausen|Bäckerei Zimmermann|Butterbäcker Höschler|Bäckerei Heisters|Bäckerei Nobis|Nobis Printen|Bäckerei Moss|Konditorei Heinemann|Bäcker Peter|Malzers Backstube|Bäckerei Horsthemke|Döbbe Bäckereien|Bäckermeister Grobe|Bäckerei Kues|Bäckerei Ernst|Bäckerei Schriewersmann|Bäckerei Brinker|Bäckerei Kanne|Bäckerei Geiping|Bäckerei Hosselmann|Bäckerei Westerhorstmann|Bäckerei Dahlmann|Bäckerei Steinbrink|Bäckerei Evertzberg|Landbäckerei Bauer|Essmann's Backstube|Kiepenkerl Bäckerei|Bäckerei Krimphove|Bäckerei Tollkötter|Bäckerei Middelberg|Bäckerei Große-Bölting|Bäckerei Knaup|Bäckerei Sporkmann|Bäckerei Hercules"
        ),
        (
            "Bäckerei",
            "Bäckerei Heberer|Bäckerei Kamps|Bäckerei Woyton|Bäckerei Steinecke|Bäckerei Junge|Bäckerei Schäfer|Bäckerei Ihle|Bäckerei Wünsche|Bäckerei Sehne|Bäckerei Lohner|Bäckerei Pappert|Bäckerei Höflinger|Bäckerei Kistenpfennig|Bäckerei Zöttl|Bäckerei Wimmer|Bäckerei Riedmair|Bäckerei Traublinger|Bäckerei Zieglmeier|Bäckerei Kutzer|Bäckerei Treiber|Bäckerei Lutz|Bäckerei Katz|Bäckerei Keim|Bäckerei Mack|Bäckerhaus Veit|Bäckerei Heitzmann|Bäckerei Armbruster|Bäckerei Grimminger|Bäckerei Maurer|Bäckerei Eifler|Bäckerei Steiskal|Bäckerei Tackmann|Bäckerei Günther|Bäckerei Ganseforth|Bäckerei Göing|Bäckerei Bosselmann|Bäckerei Langrehr|Bäckerei Dreißig|Bäckerei Exner|Bäckerei Wippler|Bäckerei Thürmann|Cinnamood|Brammibal's Donuts|Royal Donuts"
        ),
        (
            "Bäckerei",
            "Granier|Santagloria|365 Obrador|Levaduramadre|El Fornet|Panaria|Vivari|Bertiz|Ströck|Ankerbrot|DerMann|Felber|Brioche Dorée|Maison Kayser"
        ),
        (
            "Restaurant",
            "60 seconds to napoli|The ASH|bona'me|PURiNO|Okinii|L'Osteria|Vapiano|Hans im Glück|Peter Pane|Nordsee GmbH|Dean & David|Five Guys|KFC|Pizza Hut|Domino's Pizza|Subway Restaurant|Gosch|Cotidiano"
        ),
        (
            "Restaurant",
            "Popeyes|Schloss Burger|BLOCK HOUSE|Jim Block|Maredo|Road Stop|Burgerheart|Burgermeister|The Bird Burger|Ruff’s Burger|Five Diner|Schweinske|Bavaria Alm|Brauhaus Früh|Schumacher Alt|Zum Uerige|Oberbayern Brauhaus"
        ),
        (
            "Restaurant",
            "Mongo’s|Miss Miu|Takumi Ramen|Naniwa|Eat Happy|Yorma’s|Asia Hung|China Box|Sausalitos|Enchilada|Joe Peña’s|Chidonkey|MoschMosch|ALEX Gaststätten|Aposto|The Italian Shot|Little Nonna|Ruffino Pizza|Pizza Hut Delivery|deananddavid|Pommes Freunde|Frittenwerk|Currywurst Express|Döner Brothers"
        ),
        (
            "Café",
            "Café Buur|Bazzar Caffè|B12 Coffee|Carl Ferdinand Kaffeebar|Dritan Alsela|Daily by Lina|KYTO Coffee|Mercy Coffee Company|Orange Finest Coffee|Greger Café|Café Hüftgold|Café Remé|TenTen Coffee|Weird Space|Jaenner Modern Coffee"
        ),
        (
            "Café",
            "Coffee Pirates|Perfetto Caffè|Chicco di Caffè|Coffee Bay|Coffee Island|Caribou Coffee|Black Sheep Coffee|Pret A Manger|Caffè Vergnano|Caffè Pascucci|The Coffee Store|The Coffee Shop Company"
        ),
        ("Rösterei", "Kioki Coffee Roasters|Lightroast Coffee|SAMYJU Kaffeerösterei|Die Röstmeister|Kaffeerösterei Röstzeit"),
        (
            "Café",
            "Coffee-Bike|Copenhagen Coffee Lab|Einstein Kaffee|Café Extrablatt|Coffee Berry|Campus Suite|Balzac Coffee|The Coffee Bean|Caffè Nero|Costa Coffee|Segafredo Espresso|Woyton|Café Bar Celona|Café del Sol|Café Reichard|Father Carpenter|Café Kranzler|Espresso House|Coffee Fellows|Dunkin Donuts|McCafe"
        ),
        (
            "Rösterei",
            "Rösterei Vier|Schvarz Kaffee|Kaffeerösterei Schamong|Schamong Kaffee|Van Dyck Kaffee|Ernst Kaffeeröster|Heilandt Kaffeemanufaktur|Neues Schwarz|Coffee Circle|The Barn Coffee|Bonanza Coffee|Five Elephant|Man Versus Machine|Elbgold|Speicherstadt Kaffeerösterei|Public Coffee Roasters|Quijote Kaffee|Machhörndl Kaffee|JB Kaffee|Martermühle|Dinzler|Hoppenworth & Ploch|Kaffeerösterei Burg|Roastmarket|19grams|Nomad Coffee|Right Side Coffee|Syra Coffee"
        ),
        ("Post & Paket", "Deutsche Post|Hermes Germany|DPD Deutschland|GLS Germany|UPS Deutschland|Packstation"),
        (
            "Bus & Bahn",
            "Deutsche Bahn Connect|DB Navigator|DB Vertriebsgesellschaft|Transdev|National Express Rail|FlixTrain|BVG|Hamburger Hochbahn|Hamburger Verkehrsverbund|Kölner Verkehrs Betriebe|Ruhrbahn|Westfalenbahn|Bayerische Regiobahn|Münchner Verkehrsgesellschaft|SWB Bus|VRR AöR"
        ),
        ("Mobilität", "nextbike|Free Now|FREENOW"),
        ("Carsharing", "Miles Mobility|Share Now|Cambio Carsharing|Stadtmobil|Flinkster"),
        (
            "Parken",
            "EasyPark|Parkster|APCOA|Contipark|Q Park|ParkNow|Parkopedia|PayByPhone|ParkRaum-Management|ParkDepot|ParkControl|ParkOne|ParkBee"
        ),
        ("Mobilität", "MOIA|Tier Mobility|LimeBike|Bolt Operations"),
        (
            "Tankstelle",
            "BFT Tankstelle|Freie Tankstelle|CLASSIC Tankstelle|Sprint Tankstelle|ED Tankstelle|Markant Tankstelle|Tamoil|Turmöl|Tank & Rast|JET Tankstation|BayWa Tankstelle|Globus Tankstelle|Hoyer Tankstelle|OIL! Tankstelle|RATIO Tankstelle|Tankpoint|Tankpool24|SB Tankstelle"
        ),
        (
            "Tankstelle",
            "HEM Tankstelle|JET Tank|ORLEN|Star Tankstelle|Raiffeisen Tankstelle|Agip|Eni Station|Circle K|Q1 Energie|OMV Tankstelle"
        ),
        ("Raststätte", "Tank & Rast|Serways"),
        ("Autowäsche", "Mr Wash|CleanCar|IMO Car Wash"),
        ("Autoservice", "A.T.U|Carglass|Euromaster|Vergölst|Pitstop|TÜV Rheinland|TÜV Süd|DEKRA"),
        ("Ladestation", "IONITY|EnBW mobility|EWE Go|Fastned|Tesla Supercharger|Allego"),
        (
            "Fluggesellschaft",
            "Lufthansa|Eurowings|Condor Flugdienst|Ryanair|easyJet|Wizz Air|Vueling|Iberia Airlines|Air France|KLM|Turkish Airlines|SunExpress"
        ),
        ("Reise", "TUI Deutschland|DERTOUR"),
        ("Vergleichsportal", "CHECK24"),
        ("Reise", "HolidayCheck|Booking.com"),
        ("Unterkunft", "Airbnb"),
        ("Reise", "Expedia"),
        (
            "Unterkunft",
            "Hotels.com|HRS Hotel|Motel One|B&B Hotels|Premier Inn|Meininger Hotels|Accor|Marriott|Hilton|Novotel|IntercityHotel"
        ),
        ("Reise", "AIDA Cruises|GetYourGuide"),
        ("Autovermietung", "Rental Panda"),
        (
            "Energie",
            "EnBW|RWE Vertrieb|E.ON|Yello Strom|Octopus Energy|LichtBlick|Naturstrom|Eprimo|RheinEnergie|Mainova|Enercity|EWE Vertrieb|Westnetz|Netze BW|Techem|Ista SE"
        ),
        ("Wohnen", "Vonovia|LEG Wohnen|Deutsche Wohnen|Haus & Grund"),
        ("Rundfunkbeitrag", "Rundfunkbeitrag|Beitragsservice|ARD ZDF"),
        (
            "Telefon & Internet",
            "Deutsche Glasfaser|NetCologne|Tele Columbus|Pyur|Freenet|Mobilcom Debitel|Drillisch|Congstar|Blau Mobilfunk|ALDI TALK|sim.de|SIMon mobile|Lebara|Otelo"
        ),
        ("Hosting", "Strato|IONOS|Hetzner|Host Europe"),
        ("Krankenkasse", "Techniker Krankenkasse|Barmer|DAK Gesundheit|AOK|IKK Classic|Knappschaft|HEK Krankenkasse"),
        (
            "Versicherung",
            "Münchener Verein|Hallesche Krankenversicherung|SDK Süddeutsche Krankenversicherung|Süddeutsche Krankenversicherung|DKV Deutsche Krankenversicherung|DKV Krankenversicherung|Universa Krankenversicherung|Inter Krankenversicherung|LKH Landeskrankenhilfe|Landeskrankenhilfe|DFV Deutsche Familienversicherung|Deutsche Familienversicherung|Envivas|Ottonova|Bayerische Beamtenkrankenkasse|Union Krankenversicherung"
        ),
        (
            "Versicherung",
            "Europäische Reiseversicherung|ERGO Reiseversicherung|Allianz Partners|AWP P&C|TravelSecure|Würzburger Versicherung|HUK24|DA Direkt|Verti Versicherung|BavariaDirekt|Hannoversche Lebensversicherung|Europa Lebensversicherung|Die Haftpflichtkasse|Dialog Lebensversicherung|Canada Life|Stuttgarter Lebensversicherung|LV 1871|Neodigital|Getsafe"
        ),
        (
            "Versicherung",
            "WGV|HanseMerkur|Debeka|Signal Iduna|Generali|Zurich Versicherung|Württembergische Versicherung|HDI Versicherung|HDI Lebensversicherung|VHV|Provinzial|Continentale|Concordia Versicherung|Alte Leipziger|Baloise|Swiss Life|Nürnberger Versicherung|Arag|Düsseldorfer Versicherung|Düsseldorfer Krankenversicherung|Rechtsschutz Union|D.A.S. Rechtsschutz|LVM Landwirtschaftlicher|Volkswohl Bund"
        ),
        ("Finanzdienstleistung", "Wüstenrot|Schwäbisch Hall|Santander Consumer|Volkswagen Bank|BMW Bank|Mercedes Benz Bank"),
        ("Fitness", "McFit|FitX|Fitness First|Urban Sports Club|Wellpass|Clever Fit|John Reed|Kieser|Mrs Sporty"),
        (
            "Freizeit",
            "Eventim|Ticketmaster|TicketPAY|Reservix|Eventbrite|TicketSwap|Ticket.io|Ticket Regional|Ticketcorner|TicketOne|Ticket Tailor|Ticketshop NRW|Westticket|KölnTicket|Bonnticket|ADticket|See Tickets|Vivenu|TixforGigs|Tiqets|StubHub|Viagogo|FanSale|Ticketbande|Entradas.com|Wegow|Ticketek|Universe Tickets"
        ),
        ("Kino", "CinemaxX|CineStar|UCI Kinowelt|Kinopolis|Cineplex"),
        ("Freizeit", "Phantasialand|Europa Park|Movie Park"),
        (
            "Museum",
            "Kunstpalast|Kunstsammlung NRW|NRW-Forum|Neanderthal Museum|Aquazoo|Stiftung Zollverein|Museum Folkwang|Museum Ludwig|Wallraf-Richartz|Schokoladenmuseum|Haus der Geschichte|Bundeskunsthalle|Insel Hombroich|Stiftung Schloss Benrath|Deutsches Museum|Deutsches Fußballmuseum|Bergbau-Museum|Alte Pinakothek|Neue Pinakothek|Pinakothek der Moderne|Haus der Kunst|Lenbachhaus|Glyptothek|Städel Museum|Schirn Kunsthalle|Senckenberg|Hamburger Kunsthalle|Deichtorhallen|Miniatur Wunderland|Alte Nationalgalerie|Neue Nationalgalerie|Gropius Bau|Futurium|Pergamonmuseum|Bode-Museum|Staatsgalerie Stuttgart|Mercedes-Benz Museum|Porsche Museum|Technoseum|Klimahaus Bremerhaven|Universum Bremen|Phaeno|Experiminta"
        ),
        (
            "Museum",
            "Museo del Prado|Museo Reina Sofía|Thyssen-Bornemisza|Guggenheim Bilbao|Museu Picasso|Fundació Joan Miró|CaixaForum|CosmoCaixa|MACBA|Casa Batlló|La Pedrera|Sagrada Família|Louvre|Musée d'Orsay|Centre Pompidou|Rijksmuseum|Van Gogh Museum|Anne Frank House|Mauritshuis|British Museum|Tate Modern|Tate Britain|Galleria degli Uffizi|Musei Vaticani|Kunsthistorisches Museum|Fondation Beyeler"
        ),
        ("Gaming", "PlayStation Network|Sony Interactive|Nintendo|Steam Games|Valve Software"),
        ("Streaming", "Audible|Deezer|DAZN|WOW TV|Sky Deutschland|RTL Plus|Joyn|Paramount Plus|YouTube Premium"),
        (
            "Digitaldienste",
            "Adobe|Dropbox|OpenAI|Anthropic|GitHub|GitLab|JetBrains|1Password|Bitwarden|Proton|NordVPN|Cloudflare|Figma|Notion|Slack|Zoom|DeepL|Patreon|LinkedIn|Duolingo|Babbel"
        ),
        ("Kochbox", "HelloFresh"),
        ("Lieferdienst", "Just Eat|Uber Eats"),
    ]

    // A short card label is meaningful only in combination with the terminal city.
    // City, label variants, display name, business type (empty when unknown).
    struct LocalBrand {
        let city: String
        let aliases: String
        let name: String
        let type: String

        init(_ city: String, _ aliases: String, _ name: String, _ type: String) {
            self.city = city
            self.aliases = aliases
            self.name = name
            self.type = type
        }
    }

    static let localBrands: [LocalBrand] = [
        LocalBrand("ratingen", "burgerhaus|buergerhaus|burgerhaus ratingen|buergerhaus ratingen", "Bürgerhaus Ratingen", "Restaurant"),
        LocalBrand("ratingen", "benninghoven|benninghofen|bauerngarten benninghoven", "Bauerngarten Benninghoven", "Hofladen"),
        LocalBrand("ratingen", "la barca", "La Barca", "Restaurant"),
        LocalBrand("ratingen", "il mondo|il mondo ratingen", "Il Mondo Ratingen", "Restaurant"),
        LocalBrand("ratingen", "auflaufer|auflaeufer", "Aufläufer", "Restaurant"),
        LocalBrand("ratingen", "haus der gastlichkeit", "Haus der Gastlichkeit", "Restaurant"),
        LocalBrand("ratingen", "la lintdorf badgastro|la lintorf badgastro", "La Lintorf", "Restaurant"),
        LocalBrand("ratingen", "edk t kels gastro", "EDEKA Kels Gastronomie", "Restaurant"),
        LocalBrand("ratingen", "ayasofya market", "Ayasofya Market", "Supermarkt"),
        LocalBrand("ratingen", "zentrum markt ratingen|zentrum markt", "Zentrum Markt", "Supermarkt"),
        LocalBrand("ratingen", "kochshop ratingen|kochshop", "Kochshop", "Einzelhandel"),
        LocalBrand("ratingen", "back bord m hlenb ckere|back bord muhlenbackerei", "Back Bord Mühlenbäckerei", "Bäckerei"),
        LocalBrand("ratingen", "cleanline autowaschanla|cleanline autowaschanlage", "Cleanline", "Autowäsche"),
        LocalBrand("ratingen", "markus stein haircompan|haircompany ratingen", "Haircompany Ratingen", "Friseur"),
        LocalBrand("ratingen", "buergerbuero tisch|burgerburo tisch", "Bürgerbüro Ratingen", "Behörde"),
        LocalBrand("dusseldorf", "dola pinet|dola pinet dola pinet|dolat pinet", "Dola Pinet", "Restaurant"),
        LocalBrand("dusseldorf", "gta duesseld arcaden|gta dusseldorf arcaden", "Guten Tag Apotheke Düsseldorf Arcaden", "Apotheke"),
        LocalBrand("dusseldorf", "pgv barbara tophofen|pgv tophofen", "PGV Tophofen", "Parken"),
        LocalBrand("monchengladb", "karla dressen", "Gastronomiebetrieb Karla Dreßen", "Restaurant"),
        LocalBrand("dusseldorf", "gut knittkuhle", "Gut Knittkuhle", "Restaurant"),
        LocalBrand("dusseldorf", "metro campus services g|metro campus services", "METRO Campus Services", ""),
        LocalBrand("dusseldorf", "flughafen duesseldorf|flughafen dusseldorf", "Flughafen Düsseldorf", "Reise"),
        LocalBrand("dusseldorf", "duesseldorf pp hbf|dusseldorf pp hbf", "Parkplatz Düsseldorf Hbf", "Parken"),
        LocalBrand("dusseldorf", "amt gartenamt aqua", "Aquazoo Düsseldorf", "Freizeit"),
        LocalBrand("dusseldorfl", "lagardere foodservice d", "Lagardère Foodservice", "Restaurant"),
        LocalBrand("berlin", "www yoko de", "Yoko Sushi", "Restaurant"),
        LocalBrand("mucke", "kasealm", "Käsealm", "Feinkost"),
        LocalBrand("monchengladb", "dressen und sohn", "Dreßen & Sohn", "Freizeit"),
        LocalBrand("pollensa", "mad donkey", "Mad Donkey", "Café"),
        LocalBrand("llotgeta", "pierino beach", "Pierino Beach", "Restaurant"),
        LocalBrand("soller", "fundacio jardi botanic", "Jardí Botànic de Sóller", "Freizeit"),
        LocalBrand("soller", "delicias food and drink", "Delicias Food & Drinks", "Restaurant"),
        LocalBrand("soller", "sa font", "Sa Font", "Restaurant"),
        LocalBrand("port soller", "fet a soller", "Fet a Sóller", "Feinkost"),
        LocalBrand("bunyola", "jardines y eventos alfa", "Jardines de Alfabia", "Freizeit"),
        LocalBrand("palma", "es trasto", "Es Trasto", "Restaurant"),
        LocalBrand("palma mallorc", "smap plaza mayor", "SMAP Plaça Major", "Parken"),
        LocalBrand("can picafort", "licores conce", "Licores Conce", "Getränkehandel"),
        LocalBrand("can picafort", "casa rivoli", "Casa Rívoli", "Einzelhandel"),
        LocalBrand("sa pobla", "moai son baulo", "MOAI Son Bauló", "Restaurant"),
        LocalBrand("s arenal", "bier konig arenal", "Bierkönig", "Freizeit"),
        LocalBrand("velp", "abc velp b v", "ABC Restaurant Velp", "Restaurant"),
        LocalBrand("egmond aan ze", "nautilus aan zee", "Nautilus aan Zee", "Restaurant"),
        LocalBrand("egmond aan ze", "rosarias", "Rosaria’s", "Restaurant"),
        LocalBrand("egmond aan ze", "firma bes", "Firma Bes", "Einzelhandel"),
        LocalBrand("amsterdam", "dutch pancake masters", "Dutch Pancake Masters", "Restaurant"),
        LocalBrand("amsterdam", "dutch gift shop", "Dutch Gift Shop", "Einzelhandel"),
        LocalBrand("amsterdam", "the rubbrduckstore|the rubber duck store", "The Rubber Duck Store", "Einzelhandel"),
        LocalBrand("tuitjenhorn", "stichting van blanc", "Van Blanckendaell Park", "Freizeit"),
        LocalBrand("la veuve", "cocooncenter web", "Cocooncenter", "Drogerie"),
    ]

    static let knownTypes: [String: String] = {
        let brands: [(type: String, names: String)] = [
            ("Supermarkt", "REWE|NORMA|SPAR|Perfetto|Picnic|EDEKA|ALDI|Lidl|Kaufland|PENNY|Netto|tegut|denn's Biomarkt|Alnatura"),
            ("Getränkehandel", "flaschenpost"),
            ("Drogerie", "dm|Rossmann|Müller"),
            (
                "Autovermietung",
                "SIXT|Europcar|Hertz|Avis|Budget|Enterprise|Alamo|National Car Rental|Dollar|Thrifty|Green Motion|Goldcar|Centauro|OK Mobility|Record go|Drivalia|ClickRent|Wiber|Gobycar|CICAR|Cabrera Medina|AutoReisen|TopCar|Hiper Rent a Car|Vanrell|ROIG|MalagaCar|Delpaso|Marbesol|Orlando Rent a Car|PlusCar|Turisprime"
            ),
            ("Onlinehandel", "Amazon"),
            ("Mode", "Zalando"),
            ("Einrichtung", "IKEA"),
            ("Onlinehandel", "OTTO|eBay"),
            ("Elektronik", "MediaMarkt|Saturn"),
            ("Baumarkt", "OBI|Hornbach|BAUHAUS"),
            ("Bus & Bahn", "Deutsche Bahn|Rheinbahn|FlixBus"),
            ("Fahrdienst", "Uber"),
            ("Tankstelle", "Aral|Shell|Esso|TotalEnergies"),
            ("Versicherung", "Gothaer|Allianz|HUK-COBURG|AXA|Barmenia|ERGO|R+V|DEVK|CosmosDirekt"),
            ("Automobilclub", "ADAC"),
            ("Tankstelle", "JET|AVIA|Westfalen"),
            ("Tierbedarf", "Fressnapf"),
            ("Mode", "Deichmann"),
            ("Buchhandlung", "Thalia"),
            ("Sportgeschäft", "Decathlon"),
            ("Kosmetik", "Douglas"),
            ("Baumarkt", "toom"),
            ("Secondhand", "Oxfam"),
            ("Babybedarf", "Geuther"),
            ("Freizeit", "Action House|Bruch Break Dance"),
            ("Babybedarf", "Kinderleicht Mettmann"),
            ("Bäckerei", "Bäckerei Brotkorb|Simons Brotkörbchen"),
            ("Wellness", "Siam-Orchidee Thai-Massage"),
            ("Café", "teAmore|Café Alma am Mariendom"),
            ("Rösterei", "Die Kaffee Privatrösterei"),
            ("Restaurant", "Shiraz Restaurant|Haiky Asian Food|MALU"),
            ("Finanzdienstleistung", "Sparkasse|Commerzbank"),
            ("Einzelhandel", "Tchibo|Action"),
            ("Versicherung", "LVM"),
            ("Energie", "Vattenfall|E.ON"),
            ("Streaming", "Netflix|Spotify|Disney+"),
            ("Digitaldienste", "Apple|Google|Microsoft"),
            ("Telefon & Internet", "Vodafone|Telekom|O₂|1&1"),
            ("Post & Paket", "DHL"),
            ("Lieferdienst", "Lieferando|Wolt"),
            ("Restaurant", "McDonald’s|Burger King"),
            ("Café", "Starbucks"),
        ]
        var result = [String: String]()
        for brand in localBrands where !brand.type.isEmpty {
            result[brand.name.lowercased()] = brand.type
        }
        for group in groups + brands {
            for name in group.names.split(separator: "|") {
                result[name.lowercased()] = group.type
            }
        }
        return result
    }()
}
