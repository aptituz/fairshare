// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class MerchantDetectorTests: XCTestCase {
    func testNamesAndReferences() {
        for (text, expected) in [
            ("Kartenzahlung\nPERFETTO 0123/TEST", "Perfetto"),
            ("Perfetto Gourmet · Test", "Perfetto"),
            ("REWE 123 4567", "REWE"), ("Kartenzahlung\nREWE1234/TEST/DE\nKarte 000", "REWE"),
            ("Basislastschrift\nPICNIC BY BUCKAROO\nTEST", "Picnic"),
            ("AMZN MKTP DE*TEST · Bestellung", "Amazon"), ("DB Vertrieb GmbH", "Deutsche Bahn"),
            ("Kartenzahlung onl\nPAYPAL *NETFLIX", "Netflix"),
            ("PayPal Europe · Zahlung an Spotify", "Spotify"), ("ROSSMANN · Rechnung", "Rossmann"),
            ("Kartenzahlung\nPAYPAL *DIRKROSSMAN", "Rossmann"),
            ("Kartenzahlung\nTOTAL 0099 / Testort", "TotalEnergies"),
            ("PAYPAL *DROGERIEROSSMANNFIL123", "Rossmann"),
            ("SHELL1234", "Shell"), ("Shell Testort", "Shell"),
            ("Basislastschrift\nGothaer Allgemeine Versicherung AG", "Gothaer"),
            ("HUK-COBURG Versicherung", "HUK-COBURG"),
            ("Stadtwerke Beispielstadt GmbH", "Stadtwerke Beispielstadt"),
            ("Kauflannd", "Kaufland"), ("dm-drogerie markt", "dm"),
        ] {
            XCTAssertEqual(MerchantDetector.name(in: text), expected, text)
        }
    }

    func testCarRentalCompanies() {
        for (text, expected) in [
            ("Kartenzahlung FW\nSIXT 123 / TEST", "SIXT"), ("EUROPCAR IBERIA", "Europcar"),
            ("HERTZ ESPAÑA", "Hertz"), ("AVIS RENT-A-CAR", "Avis"),
            ("ENTERPRISE RENT A CAR", "Enterprise"), ("Budget Rent a Car", "Budget"),
            ("GOLDCAR SPAIN SL", "Goldcar"), ("CENTAURORENTACAR", "Centauro"),
            ("OK MOBILITY / PMI", "OK Mobility"), ("RECORD GO ALQUILER", "Record go"),
            ("CICAR1234", "CICAR"), ("PAYPAL *CABRERAMEDINA", "Cabrera Medina"),
            ("HIPER RENT A CAR", "Hiper Rent a Car"), ("WIBER RENT", "Wiber"),
        ] {
            XCTAssertEqual(MerchantDetector.name(in: text), expected, text)
        }
        for text in ["Budget Hotel", "Enterprise Software", "Dollar Store", "National Park", "OK Markt"] {
            XCTAssertNil(MerchantDetector.name(in: text))
        }
    }

    func testMuellerStoreAndPersonalNames() {
        for text in [
            "Kartenzahlung\nMUELLER.SHOP.0123.0.TEST/DE", "MÜLLER 0123", "MUELLER FIL. 42", "MULLER HANDELS GMBH", "Drogerie Müller",
            "Kartenzahlung\nMÜLLER", "MUELLERDROGERIE",
        ] {
            XCTAssertEqual(MerchantDetector.name(in: text), "Müller", text)
        }
        for text in ["Überweisung\nMüller", "Anna Müller", "Müller Bau GmbH", "Müller, Max"] {
            XCTAssertNil(MerchantDetector.name(in: text))
        }
    }

    func testStarFuelStationRequiresAStationDescriptor() {
        for text in ["Kartenzahlung\nSTAR.RATINGEN.0000/DE", "star Ratingen", "STAR Tankstelle 123"] {
            XCTAssertEqual(MerchantDetector.name(in: text), "star Tankstelle")
        }
        for text in ["Star Hotel", "Star", "Blue Star Ratingen", "Überweisung\nTestperson\nStar Ratingen"] {
            XCTAssertNil(MerchantDetector.name(in: text))
        }
        XCTAssertEqual(MerchantDetector.name(in: "Starbucks"), "Starbucks")
    }

    func testATMWithdrawals() {
        func label(_ text: String, _ cents: Int64 = -1000) -> String? {
            MerchantDetector.displayName(for: DKBBooking(date: "2025-01-01", details: text, cents: cents))
        }
        for text in ["Geldautomat", "Bargeldabhebung am Geldautomaten", "Kartenzahlung\nATM 0001"] {
            XCTAssertEqual(label(text), "Bargeldabhebung am Geldautomaten")
        }
        XCTAssertNil(label("Geldautomat", 1000))
        XCTAssertNil(label("Gebühr Geldautomat"))
        XCTAssertNil(label("Überweisung\nTestperson\nGeldautomat"))
    }

    func testAvoidsMisleadingReferences() {
        for text in [
            "", "Kartenzahlung", "Muster GmbH · REWE Einkauf", "PayPal Europe", "BREWER",
            "Überweisung\nMusterfirma\nNetflix", "DB", "REWErt", "Test Total Summe", "Shellfish", "Testperson · Amazon",
        ] {
            XCTAssertNil(MerchantDetector.name(in: text), text)
        }
    }
}

extension MerchantDetectorTests {
    func testGermanMerchantCatalog() {
        for (text, expected) in [
            ("PAYPAL *RENTALPANDA", "Rental Panda"), ("Rental.Panda/ES", "Rental Panda"),
            ("H&M 222", "H&M"), ("C&A Filiale", "C&A"), ("BUDNI 123", "BUDNI"),
            ("APOLLO.OPTIK", "Apollo Optik"), ("TKMAXX0123", "TK Maxx"),
            ("SIGNAL-IDUNA", "Signal Iduna"), ("EASYPARK", "EasyPark"),
            ("REWE Markt", "REWE"), ("KARTENZAHLUNG\nEASYpark", "EasyPark"),
            ("Deutsche Glasfaser", "Deutsche Glasfaser"), ("HAGEBAUMARKT", "hagebaumarkt"),
        ] {
            XCTAssertEqual(MerchantDetector.name(in: text), expected, text)
        }
        XCTAssertNil(MerchantDetector.name(in: "Panda"))
    }

    func testStatementBusinessExtraction() {
        XCTAssertEqual(MerchantDetector.extractedBusiness(in: "Kartenzahlung\nCAFÉ.TEST.1234/TEST/DE"), "CAFÉ TEST")
        XCTAssertEqual(MerchantDetector.extractedBusiness(in: "Kartenzahlung onl\nSUMUP * TEST.SHOP/DE"), "TEST SHOP")
        XCTAssertEqual(MerchantDetector.extractedBusiness(in: "Basislastschrift\nBeispiel Energie GmbH 123"), "Beispiel Energie")
        for text in [
            "Überweisung\nMax Muster", "Kartenzahlung\n1234567", "Basislastschrift\nPayPal Europe GmbH",
            "Kartenzahlung\nVISA.1234", "Kartenzahlung\nPAYPAL *123456", "Basislastschrift\nTestperson",
        ] {
            XCTAssertNil(MerchantDetector.extractedBusiness(in: text))
        }
    }
}

extension MerchantDetectorTests {
    func testOpenEnrichmentFallback() throws {
        for rule in OpenEnrichment.rules {
            let pattern = rule.pattern
            _ = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        }
        for (text, merchant, type) in [
            ("SUMUP *OMIO TEST", "Omio", "Reise"),
            ("LS Zaya Club Beispiel", "Zaya Club", "Freizeit"), ("AER MALAGA FINANCIERA", "Aena - Málaga Airport", "Reise"),
            ("MANOLO BAKES CC MUELL", "Manolo Bakes - Muelle Uno", "Bäckerei"),
            ("7-ELEVEN 123", "7-Eleven", "Supermarkt"), ("CHATGPT *TEST", "OpenAI", "Digitaldienste"),
        ] {
            let name = MerchantDetector.name(in: "Kartenzahlung\n" + text)
            XCTAssertEqual(name, merchant, text)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), type, text)
        }
        for text in [
            "Überweisung\nClaude Beispiel\nOmio", "Kartenzahlung\nCITIBANK EUROPE",
            "Kartenzahlung\nBAU", "Überweisung\nBP Beispiel", "Kartenzahlung\nOmiohaus",
        ] {
            XCTAssertNil(MerchantDetector.name(in: text), text)
        }
    }

    func testTurnoverCardMerchantExtraction() {
        let marker = "\nKarte 0000\nVISA Debitkartenumsatz vom 14.02.2025"
        for (text, name, type) in [
            ("SUMUP..RESTAURANT.TEST/ORT", "RESTAURANT TEST", "Restaurant"),
            ("Parkhaus Musterplatz", "Parkhaus Musterplatz", "Parken"),
            ("SPC.Koffiesalon.Beispiel", "Koffiesalon Beispiel", "Café"),
        ] {
            let extracted = MerchantDetector.extractedBusiness(in: text + marker)
            XCTAssertEqual(extracted, name)
            XCTAssertEqual(extracted.flatMap(MerchantDetector.businessType), type)
        }
        for text in ["Max Beispiel", "TESTSTADT", "PAYPAL *123456", "Überweisung\nCafe Test"] {
            XCTAssertNil(MerchantDetector.extractedBusiness(in: text + marker))
        }
        XCTAssertNil(MerchantDetector.extractedBusiness(in: "Cafe Test\nRechnung"))
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nAction"))
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nSparkasse"))
        XCTAssertEqual(MerchantDetector.name(in: "Action" + marker), "Action")
        XCTAssertEqual(MerchantDetector.name(in: "DHL" + marker), "DHL")
        XCTAssertEqual(MerchantDetector.name(in: "MUELLER.MUSTERSTADT.5678" + marker), "Müller")
        XCTAssertEqual(MerchantDetector.name(in: "ALBERT.HEIJN.123" + marker), "Albert Heijn")
        XCTAssertEqual(MerchantDetector.name(in: "InterRisk Versicherung"), "InterRisk")
    }

    func testSumUpUsesCityForAmbiguousBusinesses() {
        for (text, name, type) in [
            ("Kinderleicht/Mettmann", "Kinderleicht Mettmann", "Babybedarf"),
            ("Siam Orchidee/Ratingen", "Siam-Orchidee Thai-Massage", "Wellness"),
            ("MALU.MTEST123/ESSEN", "MALU", "Restaurant"),
            ("Malu/Essen", "MALU", "Restaurant"),
            ("Shiraz/Aachen", "Shiraz Restaurant", "Restaurant"),
            ("Action House/Mönchengladbach", "Action House", "Freizeit"),
            ("Break Dance/Duesseldorf", "Bruch Break Dance", "Freizeit"),
            ("Simons Brotkörbchen/Düsseldorf", "Simons Brotkörbchen", "Bäckerei"),
            ("Cafe Alma am Mariendom/Velbert", "Café Alma am Mariendom", "Café"),
        ] {
            let detected = MerchantDetector.name(in: "Kartenzahlung\nSumUp * " + text + "/DE")
            XCTAssertEqual(detected, name)
            XCTAssertEqual(detected.flatMap(MerchantDetector.businessType), type)
        }
        XCTAssertNil(MerchantDetector.name(in: "SumUp * Kinderleicht/Beispielstadt"))
        XCTAssertNil(MerchantDetector.name(in: "SumUp * MALU.MTEST123/Berlin"))
        XCTAssertNil(MerchantDetector.name(in: "SumUp * MALU Mode/Essen"))
        XCTAssertNil(MerchantDetector.name(in: "Shiraz/Aachen"))
        XCTAssertNil(MerchantDetector.providerSuggestion("SumUp * Siam Orchidee")?.type)
    }

    func testFairgroundOperatorRequiresBusinessContext() {
        for text in ["SumUp * Harry Bruchs Sch/TEST", "Harry Bruch’s Schwarzwaldchristel UG"] {
            let name = MerchantDetector.name(in: text)
            XCTAssertEqual(name, "Harry Bruch’s Schwarzwaldchristel")
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Freizeit")
        }
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nHarry Bruch"))
        XCTAssertNil(MerchantDetector.name(in: "Harry Bruchs Sch"))
    }

    func testPopeyes() {
        for text in ["POPEYES", "Popeyes Louisiana Kitchen"] {
            let name = MerchantDetector.name(in: "Kartenzahlung\n" + text + "/TEST")
            XCTAssertEqual(name, "Popeyes")
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Restaurant")
        }
    }

    func testRestaurantBrandsAndAbbreviations() {
        for text in [
            "60.SECONDS.TO.NAPOLI", "60SECONDSTONAPOLI", "60SECONDS TO NAPOLI",
            "SUMUP *60 SECONDSTONAPOLI", "The ASH", "BONA.ME", "PURiNO", "OKINII", "Frittenwerk",
        ] {
            let name = MerchantDetector.name(in: "Kartenzahlung\n" + text + "/TEST")
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Restaurant", text)
        }
        XCTAssertNil(MerchantDetector.businessType(for: "Napoli"))
        XCTAssertNil(MerchantDetector.businessType(for: "60 Seconds"))
    }

    func testCoffeeShops() {
        for alias in ["CPH.COFFEE.LAB", "CPHCOFFEELAB", "CPH CoffeeLab", "Copenhagen Coffee Lab"] {
            XCTAssertEqual(MerchantDetector.name(in: alias), "Copenhagen Coffee Lab")
        }
        for text in ["CPH.COFFEE.LAB", "CPHCOFFEELAB", "Copenhagen Coffee Lab", "Test Coffee House", "Test Coffee Shop"] {
            let name = MerchantDetector.name(in: text) ?? text
            XCTAssertEqual(MerchantDetector.businessType(for: name), "Café", text)
        }
        XCTAssertNil(MerchantDetector.businessType(for: "Coffee Supplies"))
    }

    func testSupermarketBranchDescriptors() {
        for text in ["Penny", "PENNY1234", "PENNY.MARKT.123", "NETTO 123", "NORMA", "SPAR", "Mercadona"] {
            let name = MerchantDetector.name(in: "Kartenzahlung\n" + text)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Supermarkt", text)
        }
        XCTAssertNil(MerchantDetector.name(in: "Pennywise"))
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nTestperson\nNetto"))
    }

    func testBioMarktInTurnoverAndMonthlyStatements() {
        for text in ["BioMarkt", "BIOMARKT123/TEST", "Bio-Markt Musterstadt", "Kartenzahlung\nBio Markt 42"] {
            let booking = DKBBooking(date: "2026-01-01", details: text, cents: -100)
            let name = MerchantDetector.displayName(for: booking)
            XCTAssertEqual(name, "BioMarkt", text)
            XCTAssertEqual(MerchantDetector.businessType(for: booking, merchantName: name), "Supermarkt", text)
        }
        XCTAssertEqual(MerchantDetector.name(in: "denns Biomarkt"), "denn's Biomarkt")
        XCTAssertNil(MerchantDetector.name(in: "BioMarketing"))
    }

    func testMultilingualSupermarketLabels() {
        for text in [
            "Germán Supermarkt", "TEST.SUPERMARKET", "Supermercat Exemple", "Super Market",
            "Super-Markt", "Supermercados Ejemplo", "Supermercats",
        ] {
            let name = MerchantDetector.extractedBusiness(in: "Kartenzahlung\n" + text + "/TEST")
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Supermarkt", text)
        }
        for text in ["Super Hotel", "Super", "Market Research", "Supermarketing"] {
            XCTAssertNotEqual(MerchantDetector.businessType(for: text), "Supermarkt")
        }
    }

    func testBusinessTypesForBrandsAndLocalMerchants() {
        for (details, expected) in [
            ("STAR Ratingen", "Tankstelle"), ("Shell 123", "Tankstelle"),
            ("REWE Markt", "Supermarkt"), ("Gothaer", "Versicherung"), ("Rossmann", "Drogerie"),
            ("Kamps", "Bäckerei"), ("Rental Panda", "Autovermietung"), ("McDonalds", "Restaurant"),
            ("Kartenzahlung\nPIZZERIA.TEST/DE", "Restaurant"),
            ("Kartenzahlung\nHOFBÄCKEREI.MUSTER/DE", "Bäckerei"),
            ("Kartenzahlung\nCAFE.TEST/DE", "Café"), ("Kartenzahlung\nTEST.TANKSTELLE/DE", "Tankstelle"),
            ("ALDI TALK", "Telefon & Internet"), ("Uber Eats", "Lieferdienst"),
        ] {
            let name = MerchantDetector.name(in: details) ?? MerchantDetector.extractedBusiness(in: details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), expected, details)
        }
        XCTAssertNil(MerchantDetector.businessType(for: "Testfirma"))
        XCTAssertNil(MerchantDetector.businessType(for: "Tankstellenweg"))
    }

    func testBakeriesAndLocalCraftPatterns() {
        for (details, expectedName) in [
            ("Kartenzahlung\nBAECKEREI.BUESCH.123/DE", "Bäckerei Büsch"),
            ("Kartenzahlung\nBUESCH.42/RATINGEN/DE", "Bäckerei Büsch"),
            ("Kartenzahlung\nBÜSCH.42/DE", "Bäckerei Büsch"),
            ("Kartenzahlung\nOEHME.12/DUESSELDORF/DE", "Bäckerei Oehme"),
            ("Kartenzahlung\nIHR.BAECKER.SCHUEREN/RATINGEN/DE", "Ihr Bäcker Schüren"),
            ("Kartenzahlung\nSCHUEREN.RATINGEN/DE", "Ihr Bäcker Schüren"),
            ("Kartenzahlung\nTERBUYKEN.012/DE", "Bäckerei Terbuyken"),
            ("Kartenzahlung\nSCHOLLIN.45/DE", "Bäckerei Schollin"),
            ("Kartenzahlung\nMALZERS.BACKSTUBE/DE", "Malzers Backstube"),
            ("Kartenzahlung\nDOEBBE.012/DE", "Döbbe Bäckereien"),
            ("Kartenzahlung\nMERZENICH.KOELN/DE", "Bäckerei Merzenich"),
            ("Kartenzahlung\nBAECKER.GOERTZ.12/DE", "Bäcker Görtz"),
            ("Kartenzahlung\nZEIT.FUER.BROT/DE", "Zeit für Brot"),
            ("Kartenzahlung\nSCHAEFER'S.123/DE", "Schäfer's"),
            ("Kartenzahlung\nDIE.LOHNERS.42/DE", "Die Lohners"),
            ("Kartenzahlung\nSANTAGLORIA.BCN/ES", "Santagloria"),
            ("Kartenzahlung\nGRANIER.MADRID/ES", "Granier"),
            ("Kartenzahlung\nBAECKEREI.MUSTER/DE", "Baeckerei Muster"),
            ("Kartenzahlung\nKONDITOREI.MUSTER/DE", "Konditorei Muster"),
            ("Kartenzahlung\nBACKSTUBE.MUSTER/DE", "Backstube Muster"),
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, expectedName, details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Bäckerei", details)
        }
        XCTAssertEqual(MerchantDetector.name(in: "Görtz Schuhe"), "Görtz")
        XCTAssertEqual(MerchantDetector.businessType(for: "Görtz"), "Mode")
        for text in [
            "Überweisung\nMax Oehme", "Überweisung\nAnna Büsch", "Überweisung\nHans Bäcker",
            "Gebr. Heinemann", "Kartenzahlung\nGOING.TO.WORK/DE",
        ] {
            XCTAssertNil(MerchantDetector.name(in: text), text)
        }
        for label in ["Muster Backshop", "Boulangerie Test", "Panaderia Central", "Forn de Pa Test"] {
            XCTAssertEqual(MerchantDetector.businessType(for: label), "Bäckerei", label)
        }
        XCTAssertNil(MerchantDetector.businessType(for: "Linebacker"))
    }

    func testPharmaciesAndTruncatedLabels() {
        for (details, expectedName) in [
            ("Kartenzahlung\nMAXMO.APOTHEKE/RATINGEN/DE", "MAXMO Apotheke"),
            ("Kartenzahlung\nMAXMO.DUESSELDORF/DE", "MAXMO Apotheke"),
            ("Kartenzahlung\nEASYAPOTHEKE.12/DE", "easyApotheke"),
            ("Kartenzahlung\nREDCARE.PHARMACY/NL", "Shop Apotheke"),
            ("Kartenzahlung onl\nPAYPAL *APODISCOUNTER", "Apodiscounter"),
            ("Kartenzahlung\nMEDICON.APOTHEKE/DE", "Medicon Apotheke"),
            ("Kartenzahlung\nADLER.APOTHEKE/RATINGEN/DE", "Adler Apotheke"),
            ("Kartenzahlung\nMARIENAPOTHEKE/DE", "Marienapotheke"),
            ("Kartenzahlung\nSTADT-APOTH./RATINGEN/DE", "Stadt-Apoth"),
            ("Kartenzahlung\nAPOTHEKE.AM.MARKT/DE", "Apotheke Am Markt"),
            ("Kartenzahlung\nFARMACIA.CENTRAL/ES", "Farmacia Central"),
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, expectedName, details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Apotheke", details)
        }
        for text in ["Deutsche Apotheker- und Ärztebank", "apoBank"] {
            XCTAssertNil(MerchantDetector.name(in: text), text)
            XCTAssertNil(MerchantDetector.businessType(for: text), text)
        }
    }

    func testWGVAndInsuranceVariants() {
        for details in [
            "Basislastschrift\nWuertt. Gemeinde-Versicherung a.G. Rechtsschutz",
            "Basislastschrift\nWürttembergische Gemeinde-Versicherung a.G.",
            "Basislastschrift\nWGV-Versicherung AG",
            "WGV Himmelblau",
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, "WGV", details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Versicherung", details)
        }
        XCTAssertEqual(MerchantDetector.businessType(for: "Muster Lebensversicherung"), "Versicherung")
    }

    func testAppleBillingVariantsAndApplePayExclusion() {
        for details in [
            "Kartenzahlung\nAPPLE.COM/BILL/ITUNES.COM/IE",
            "Kartenzahlung\nAPPLE.COM/DE/DUESSELDORF/DE",
            "Kartenzahlung\nAPPLE.DISTRIBUTION.INTL/IE",
            "Kartenzahlung\nAPPLE.STORE.R365/DE",
            "Kartenzahlung\nAPPLE.DUESSELDORF/DE",
            "Kartenzahlung onl\nPAYPAL *APPLE",
            "Kartenzahlung onl\nPAYPAL *APPLE DISTR",
            "Basislastschrift\nPayPal Europe S.a.r.l. et Cie S.C.A\n1042345678901 PP.1234.PP . Ihr Einkauf bei\nAPPLE DISTRIBUTION INTERNATIONAL",
            "Basislastschrift\nPayPal Europe S.a.r.l. et Cie S.C.A\n1042345678901 PP.1234.PP . APPLE, Ihr Einkauf bei APPLE",
            "Kartenzahlung\nAPL*ITUNES.COM/BILL",
            "Kartenzahlung\nICLOUD.COM/IE",
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, "Apple", details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Digitaldienste", details)
        }
        for details in ["Kartenzahlung\nAPPLE PAY", "Kartenzahlung\nAPPLE.PIE.CAFE/DE", "Überweisung\nTestperson\nApple"] {
            XCTAssertNil(MerchantDetector.name(in: details), details)
        }
    }

    func testGoogleBillingVariantsAndGooglePayExclusion() {
        for details in [
            "Kartenzahlung\nGOOGLE *Google One/g.co/helppay#/IE",
            "Kartenzahlung\nGOOGLE *SomeApp/IE",
            "Kartenzahlung\nGOOGLE.IRELAND.LIMITED/IE",
            "Kartenzahlung\nGOOGLE PAYMENT IRELAND LTD",
            "Kartenzahlung\nGOOGLE.STORE/DE",
            "Kartenzahlung onl\nPAYPAL *GOOGLE",
            "Basislastschrift\nPayPal Europe S.a.r.l. et Cie S.C.A\n1042345678901 PP.1234.PP . Ihr Einkauf bei\nGOOGLE PAYMENT IRELAND LIMITED",
            "Basislastschrift\nPayPal Europe S.a.r.l. et Cie S.C.A\n1042345678901 PP.1234.PP . GOOGLE, Ihr Einkauf bei GOOGLE",
            "Basislastschrift\nGoogle Commerce Limited",
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, "Google", details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Digitaldienste", details)
        }
        for details in ["Kartenzahlung\nGOOGLE PAY", "Überweisung\nTestperson\nGoogle"] {
            XCTAssertNil(MerchantDetector.name(in: details), details)
        }
    }

    func testMuseumsAndCulturalVenues() {
        for (details, expectedName) in [
            ("Kartenzahlung\nKUNSTPALAST.DUESSELDORF/DE", "Kunstpalast"),
            ("Kartenzahlung\nNEANDERTHAL.MUSEUM/METTMANN/DE", "Neanderthal Museum"),
            ("Kartenzahlung\nMUSEUM.FOLKWANG/ESSEN/DE", "Museum Folkwang"),
            ("Kartenzahlung\nRIJKSMUSEUM.AMSTERDAM/NL", "Rijksmuseum"),
            ("Kartenzahlung\nMUSEO.DEL.PRADO/MADRID/ES", "Museo del Prado"),
            ("Kartenzahlung\nCAIXAFORUM.BARCELONA/ES", "CaixaForum"),
            ("Kartenzahlung\nSTADTMUSEUM.MUSTER/DE", "Stadtmuseum Muster"),
            ("Kartenzahlung\nKUNSTHALLE.MUSTER/DE", "Kunsthalle Muster"),
            ("Kartenzahlung\nMUSEU.MUSTER/ES", "Museu Muster"),
            ("Kartenzahlung\nMUSEE.EXEMPLE/FR", "Musee Exemple"),
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, expectedName, details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Museum", details)
        }
        for label in ["Muster Kunstmuseum", "Historisches Museum", "Alte Pinakothek", "Museumsshop Test"] {
            XCTAssertEqual(MerchantDetector.businessType(for: label), "Museum", label)
        }
        XCTAssertNil(MerchantDetector.businessType(for: "Museumstrasse"))
        XCTAssertNil(MerchantDetector.businessType(for: "Rhein-Galerie"))
    }

    func testCoffeeRoasteries() {
        for (details, expectedName) in [
            ("Kartenzahlung\nROESTEREI.VIER/DUESSELDORF/DE", "Rösterei Vier"),
            ("Kartenzahlung\nSCHVARZ.KAFFEE/DUESSELDORF/DE", "Schvarz Kaffee"),
            ("Kartenzahlung\nCOFFEE.CIRCLE/BERLIN/DE", "Coffee Circle"),
            ("Kartenzahlung\nELBGOLD.HAMBURG/DE", "Elbgold"),
            ("Kartenzahlung\nKAFFEEROESTEREI.MUSTER/DE", "Kaffeeroesterei Muster"),
            ("Kartenzahlung\nMUSTER.ROESTEREI/DE", "Muster Roesterei"),
            ("Kartenzahlung\nPRIVATROESTEREI.TEST/DE", "Privatroesterei Test"),
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, expectedName, details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Rösterei", details)
        }
        for label in ["Test Coffee Roasters", "Muster Roastery", "Torrefazione Roma", "Koffiebranderij Test"] {
            XCTAssertEqual(MerchantDetector.businessType(for: label), "Rösterei", label)
        }
        XCTAssertNil(MerchantDetector.businessType(for: "Chicken Roaster"))
    }

    func testMunicipalitiesAndPublicAuthorities() {
        for (details, expectedName) in [
            ("Basislastschrift\nStadt Ratingen\nKita-Beitrag", "Stadt Ratingen"),
            ("Basislastschrift\nStadt Ratingen - Stadtkasse", "Stadt Ratingen"),
            ("Überweisung\nStadtkasse Ratingen", "Stadtkasse Ratingen"),
            ("Basislastschrift\nLandeshauptstadt Düsseldorf", "Landeshauptstadt Düsseldorf"),
            ("Basislastschrift\nKreis Mettmann", "Kreis Mettmann"),
            ("Gutschrift\nAgentur für Arbeit Musterstadt", "Agentur für Arbeit"),
            ("Zahlungseingang\nBUNDESAGENTUR FUER ARBEIT - SERVICE-HAUS", "Bundesagentur für Arbeit"),
            ("Bundesagentur f. Arbeit-Familienkasse · Zahlung", "Familienkasse"),
            ("BA Familienkasse · Zahlung", "Familienkasse"),
            ("SEPA-Gutschrift\nJobcenter Musterstadt", "Jobcenter"),
            ("Deutsche Rentenversicherung Bund · Rente", "Deutsche Rentenversicherung"),
            ("Überweisung\nLandesjustizkasse Musterland", "Landesjustizkasse"),
            ("Gutschrift\nLandesamt für Besoldung und Versorgung NRW", "Landesamt für Besoldung und Versorgung"),
            ("Überweisung\nFinanzamt Mettmann", "Finanzamt Mettmann"),
            ("Zahlungseingang\nFamilienkasse Nordrhein-Westfalen", "Familienkasse"),
            ("Basislastschrift\nHauptzollamt Düsseldorf", "Hauptzollamt Düsseldorf"),
        ] {
            let name = MerchantDetector.name(in: details)
            XCTAssertEqual(name, expectedName, details)
            XCTAssertEqual(name.flatMap(MerchantDetector.businessType), "Behörde", details)
        }
        for details in [
            "Gutschrift\nMax Muster\nAgentur für Arbeit", "Agentur für Werbung", "Kartenzahlung\nSTADT.HOTEL/DE",
            "Kartenzahlung\nSTADT.CAFE/DE", "Überweisung\nMax Muster\nStadt Ratingen",
        ] {
            XCTAssertNil(MerchantDetector.name(in: details), details)
        }

        let kitaBooking = DKBBooking(
            date: "2026-10-01",
            details: "Basislastschrift\nStadt Ratingen\nKitagebühren 10/2026",
            cents: -28000
        )
        let kitaMerchant = MerchantDetector.displayName(for: kitaBooking)
        XCTAssertEqual(kitaMerchant, "Stadt Ratingen")
        XCTAssertEqual(MerchantDetector.businessType(for: kitaBooking, merchantName: kitaMerchant), "Kita & Betreuung")

        let taxBooking = DKBBooking(
            date: "2026-10-01",
            details: "Basislastschrift\nStadt Ratingen\nGrundsteuer B",
            cents: -12000
        )
        XCTAssertEqual(MerchantDetector.businessType(for: taxBooking, merchantName: "Stadt Ratingen"), "Steuern")

        let wasteBooking = DKBBooking(
            date: "2026-10-01",
            details: "Basislastschrift\nStadt Ratingen\nAbfallgebühren",
            cents: -9500
        )
        XCTAssertEqual(MerchantDetector.businessType(for: wasteBooking, merchantName: "Stadt Ratingen"), "Versorgung")

        let personalKitaTransfer = DKBBooking(
            date: "2026-10-01",
            details: "Überweisung\nMax Muster\nAnteil Kitagebühren",
            cents: -14000
        )
        XCTAssertNil(MerchantDetector.businessType(for: personalKitaTransfer, merchantName: nil))
    }
}

extension MerchantDetectorTests {
    func testRatingenSupermarketAlias() {
        for details in ["Kartenzahlung\nEDK.MK.RATINGEN/DE", "edk mk ratingen · Einkauf"] {
            let merchant = MerchantDetector.name(in: details)
            XCTAssertEqual(merchant, "EDEKA")
            XCTAssertEqual(merchant.flatMap(MerchantDetector.businessType), "Supermarkt")
        }
        XCTAssertNil(MerchantDetector.name(in: "Kartenzahlung\nEDK Technik/DE"))
    }
}

extension MerchantDetectorTests {
    func testTicketSellersAndPaymentDescriptors() {
        for (details, name) in [
            ("Kartenzahlung\nTICKETPAYEU/DE", "TicketPAY"),
            ("TicketPAY.eu · Bestellung", "TicketPAY"),
            ("Basislastschrift\nPayPal Europe\nZahlung an TICKETPAYEU", "TicketPAY"),
            ("CTS EVENTIM AG", "Eventim"), ("Ticket Master", "Ticketmaster"),
            ("RESERVIX GmbH", "Reservix"), ("TICKET.IO", "Ticket.io"),
            ("KoelnTicket", "KölnTicket"), ("Eventbrite", "Eventbrite"),
        ] {
            let detected = MerchantDetector.name(in: details)
            XCTAssertEqual(detected, name, details)
            XCTAssertEqual(detected.flatMap(MerchantDetector.businessType), "Freizeit", details)
        }
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nMuster Person\nTicketPAYEU"))
        XCTAssertNil(MerchantDetector.name(in: "Kartenzahlung\nTICKET AUTOMAT"))
    }
}

extension MerchantDetectorTests {
    func testParkingAcrossStatementFormats() {
        for text in [
            "Parkhaus Zentrum", "Cityparkhaus", "Kartenzahlung\nTiefgarage Mitte",
            "Parkgebühren", "Parkscheinautomat", "Easy Park GmbH", "EASY.PARK",
            "EasyPark", "Q-Park", "PayByPhone", "ParkDepot", "Contipark", "Parkster", "APCOA",
        ] {
            let booking = DKBBooking(date: "2026-01-01", details: text, cents: -100)
            let item = TransactionCategorizer.evaluate(bookings: [booking], profile: .init()).first
            XCTAssertEqual(item?.businessType, "Parken", text)
        }
        XCTAssertEqual(MerchantDetector.name(in: "Easy Park GmbH"), "EasyPark")
        for text in ["Freizeitpark", "Hotel am Park", "Movie Park", "Überweisung\nMuster\nParkgebühren"] {
            let booking = DKBBooking(date: "2026-01-01", details: text, cents: -100)
            XCTAssertNotEqual(MerchantDetector.businessType(for: booking, merchantName: nil), "Parken", text)
        }
    }
}

extension MerchantDetectorTests {
    func testBusinessTypeFromCounterpartyWithoutKnownMerchant() {
        for (text, expected) in [
            ("Restaurant.Aphrodite/Beispielstadt\nVISA Debitkartenumsatz", "Restaurant"),
            ("Kartenzahlung\nRestaurant.Aphrodite", "Restaurant"),
            ("Basislastschrift\nBistro.Muster", "Restaurant"),
            ("Supermarkt Beispiel · Einkauf", "Supermarkt"),
            ("Überweisung\nTiefgarage Zentrum\nRechnung", "Parken"),
            ("Café.Muster", "Café"),
        ] {
            let booking = DKBBooking(date: "2026-01-01", details: text, cents: -100)
            let item = TransactionCategorizer.evaluate(bookings: [booking], profile: .init()).first
            XCTAssertEqual(item?.businessType, expected, text)
        }
        for text in ["Überweisung\nAlex Beispiel\nRestaurant", "Alex Beispiel · Restaurant", "Muster/Restaurant"] {
            let booking = DKBBooking(date: "2026-01-01", details: text, cents: -100)
            XCTAssertNil(MerchantDetector.businessType(for: booking, merchantName: nil), text)
        }
    }
}

extension MerchantDetectorTests {
    func testElectronicsMerchantsAndBudgetSuggestions() {
        for name in [
            "Coolblue", "PAYPAL *COOL.BLUE", "CoolblueDE", "Cyber Port", "Galaxus",
            "Notebooks Billiger", "Caseking", "Muster Elektronikmarkt", "Expert Klein", "Mind Factory",
        ] {
            let booking = DKBBooking(date: "2026-03-04", details: name, cents: -800)
            let items = TransactionCategorizer.evaluate(bookings: [booking], profile: .init())
            let item = items[0]
            XCTAssertEqual(item.businessType, "Elektronik", name)
            XCTAssertEqual(TransactionRowFormatting.subtitle(for: item), "04.03.26 • Elektronik", name)
            let suggestions = TransactionCategorizer.suggestions(
                for: item, in: items,
                categories: [
                    CategoryResponse(id: 5, name: "Hardware", type: .expense, rank: 1)
                ], sharedBudgetItems: [])
            XCTAssertEqual(suggestions.first?.assignment, .category(id: 5, name: "Hardware"), name)
        }
        XCTAssertEqual(MerchantDetector.name(in: "Cool Blue"), "Coolblue")
        XCTAssertNil(MerchantDetector.name(in: "Expert"))
    }
}

extension MerchantDetectorTests {
    func testBarbersStationeryAndGardenCenters() {
        for (text, name, type) in [
            ("MC.PAPER 045", "McPaper", "Schreibwaren"),
            ("MCPAPERAG", "McPaper", "Schreibwaren"),
            ("OTTO OFFICE", "OTTO Office", "Schreibwaren"),
            ("OFFICE-DISCOUNT", "office discount", "Schreibwaren"),
            ("SCHLEY'S BLUMENPARADIES", "Schley’s Blumenparadies", "Garten & Blumen"),
            ("SCHLEYS BLUMENPARADIES", "Schley’s Blumenparadies", "Garten & Blumen"),
            ("Blumen.Risse", "Blumen Risse", "Garten & Blumen"),
        ] {
            let booking = DKBBooking(date: "2025-01-01", details: "Kartenzahlung\n" + text + "/TEST", cents: -100)
            let detected = MerchantDetector.displayName(for: booking)
            XCTAssertEqual(detected, name, text)
            XCTAssertEqual(MerchantDetector.businessType(for: booking, merchantName: detected), type, text)
        }
        for text in ["BarberShop", "Nord Barber Shop", "Barber-Shop", "CityBarbershop", "Haarstudio Test", "Frisoer Test"] {
            XCTAssertEqual(MerchantDetector.businessType(for: text), "Friseur", text)
        }
        XCTAssertEqual(MerchantDetector.businessType(for: "Test Bürobedarf"), "Schreibwaren")
        XCTAssertEqual(MerchantDetector.businessType(for: "Gärtnerei Test"), "Garten & Blumen")
        XCTAssertNil(MerchantDetector.businessType(for: "Alex Barber"))
        XCTAssertNil(MerchantDetector.businessType(for: "Paper Street"))
    }
}

extension MerchantDetectorTests {
    func testRegionalFuelStationDescriptors() {
        for (text, name) in [
            ("STAR..Düsseldorf", "star Tankstelle"), ("STAR.DUESSELDORF", "star Tankstelle"),
            ("STAR DUSSELDORF 123", "star Tankstelle"), ("STAR..Mönchengladbach", "star Tankstelle"),
            ("JET 1234", "JET"), ("HEM.KREFELD", "HEM Tankstelle"), ("BFT.Station", "BFT Tankstelle"),
            ("AVIA.TS", "AVIA"), ("Q1.Köln", "Q1 Energie"), ("SPRINT.TANKSTELLE", "Sprint Tankstelle"),
        ] {
            for details in [text, "Kartenzahlung\n" + text + "/TEST"] {
                let booking = DKBBooking(date: "2025-01-01", details: details, cents: -100)
                let merchant = MerchantDetector.displayName(for: booking)
                XCTAssertEqual(merchant, name, text)
                XCTAssertEqual(MerchantDetector.businessType(for: booking, merchantName: merchant), "Tankstelle", text)
            }
        }
        for text in ["Starbucks Düsseldorf", "STAR HOTEL", "Star Cinema", "Jet Set", "Blue Star Düsseldorf", "Q1 Bericht"] {
            let booking = DKBBooking(date: "2025-01-01", details: text, cents: -100)
            XCTAssertNotEqual(
                MerchantDetector.businessType(for: booking, merchantName: MerchantDetector.displayName(for: booking)), "Tankstelle", text)
        }
    }
}

extension MerchantDetectorTests {
    func testCoffeeBikeBranches() {
        for details in ["Coffee-Bike-Mülheim", "COFFEE.BIKE.TESTORT", "Kartenzahlung\nCOFFEEBIKE 123/TEST", "Coffee Bike · Test"] {
            let booking = DKBBooking(date: "2025-01-01", details: details, cents: -100)
            let merchant = MerchantDetector.displayName(for: booking)
            XCTAssertEqual(merchant, "Coffee-Bike", details)
            XCTAssertEqual(MerchantDetector.businessType(for: booking, merchantName: merchant), "Café", details)
        }
    }
}

extension MerchantDetectorTests {
    func testCafeNamesAndAmbiguousSupermarket() {
        for (text, name) in [
            ("CAFE.BUUR", "Café Buur"), ("CAFE HUEFTGOLD", "Café Hüftgold"),
            ("BAZZAR.CAFFE", "Bazzar Caffè"), ("COFFEEPIRATES", "Coffee Pirates"),
            ("COFFEE.BAY", "Coffee Bay"), ("TENTEN COFFEE", "TenTen Coffee"),
            ("CHICCO DI CAFFE", "Chicco di Caffè"), ("PERFETTO CAFFE", "Perfetto Caffè"),
            ("PERFETTO.MUELHEIM", "Perfetto Caffè"), ("DRITAN ALSELA", "Dritan Alsela"),
        ] {
            let booking = DKBBooking(date: "2025-01-01", details: "Kartenzahlung\n" + text + "/TEST", cents: -100)
            let merchant = MerchantDetector.displayName(for: booking)
            XCTAssertEqual(merchant, name, text)
            XCTAssertEqual(MerchantDetector.businessType(for: booking, merchantName: merchant), "Café", text)
        }
        for text in ["Kaffeebar Test", "Espresso-Bar", "Testkaffeehaus", "Caffè Test"] {
            XCTAssertEqual(MerchantDetector.businessType(for: text), "Café", text)
        }
        XCTAssertEqual(MerchantDetector.name(in: "PERFETTO GOURMET"), "Perfetto")
        XCTAssertEqual(MerchantDetector.businessType(for: "Coffee Roasters"), "Rösterei")
        XCTAssertNil(MerchantDetector.businessType(for: "Coffee"))
    }
}
