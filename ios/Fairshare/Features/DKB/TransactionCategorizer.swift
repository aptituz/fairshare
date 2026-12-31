// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum CategoryAssignment: Codable, Equatable, Hashable, Sendable {
    case category(id: Int64, name: String)
    case budgetItem(id: Int64, name: String, categoryId: Int64?, categoryName: String?)
    case ignored

    func matches(_ type: BudgetItemType, categories: [Int64: CategoryResponse], budgets: [BudgetItemResponse]) -> Bool {
        switch self {
        case let .category(id, _): return categories[id]?.type == type
        case let .budgetItem(id, _, _, _):
            return budgets.contains { $0.stableCategorizationId == id && $0.type == type }
        case .ignored: return false
        }
    }

    var isIgnored: Bool {
        if case .ignored = self { return true }
        return false
    }

    var isBudgetItem: Bool {
        if case .budgetItem = self { return true }
        return false
    }

    func displayName(
        using categories: [CategoryResponse],
        budgetItems: [BudgetItemResponse] = []
    ) -> String {
        switch self {
        case .ignored:
            return "Ignoriert"
        case let .category(id, fallbackName):
            return categories.first(where: { $0.id == id })?.name ?? fallbackName
        case let .budgetItem(id, fallbackName, _, _):
            return budgetItems.first(where: { $0.stableCategorizationId == id })?.name
                ?? budgetItems.first(where: { $0.id == id })?.name
                ?? fallbackName
        }
    }

    func parentCategoryName(
        using categories: [CategoryResponse],
        budgetItems: [BudgetItemResponse] = []
    ) -> String? {
        guard case let .budgetItem(id, _, fallbackCategoryId, fallbackCategoryName) = self else {
            return nil
        }
        let liveCategoryId =
            budgetItems.first(where: { $0.stableCategorizationId == id })?.categoryId
            ?? budgetItems.first(where: { $0.id == id })?.categoryId
            ?? fallbackCategoryId
        if let liveCategoryId, let liveName = categories.first(where: { $0.id == liveCategoryId })?.name {
            return liveName
        }
        return fallbackCategoryName
    }
}

extension BudgetItemResponse {
    var stableCategorizationId: Int64? {
        rootBudgetItemId ?? id
    }
}

enum CategorizationSource: Equatable, Sendable {
    case manual
    case account
    case creditor
    case counterparty
    case merchantAmount
    case merchant
    case businessType

    var label: String {
        switch self {
        case .manual: return "Manuell"
        case .account: return "IBAN-Regel"
        case .creditor: return "Gläubiger-ID-Regel"
        case .counterparty: return "Gegenpartei-Regel"
        case .merchantAmount: return "Empfänger/Absender + Betrag"
        case .merchant: return "Händler-Regel"
        case .businessType: return "Branchen-Regel"
        }
    }
}

enum CategorizationScope: String, CaseIterable, Identifiable, Sendable {
    case singleBooking
    case account
    case creditor
    case counterparty
    case merchantAmount
    case merchant
    case businessType

    var id: String { rawValue }
}

struct CategorizationResolution: Equatable, Sendable {
    let assignment: CategoryAssignment
    let source: CategorizationSource
}

struct MerchantCorrection: Codable, Equatable, Sendable {
    #if DEBUG
    var training: MerchantExample?
    #endif
    let name: String
    let type: String?
}

struct MerchantAmountRule: Codable, Equatable, Sendable {
    let merchant: String
    let cents: Int64
    let assignment: CategoryAssignment

    static func key(_ merchant: String, _ cents: Int64) -> String {
        "\(cents)|\(TransactionCategorizer.normalizedKey(merchant))"
    }

    static func title(_ merchant: String, _ cents: Int64) -> String {
        let amount = (Decimal(cents) / 100).formatted(.currency(code: "EUR"))
        return "„\(merchant)“ · \(amount)"
    }
}

struct CategorizationProfile: Codable, Equatable, Sendable {
    var destination: StatementDestination?
    var corrections: [String: MerchantCorrection]?

    var bookingOverrides: [String: CategoryAssignment] = [:]
    var counterpartyRules: [String: CategoryAssignment]?
    var identifierRules: [String: CategoryAssignment]?
    var amountRules: [String: MerchantAmountRule]?
    var merchantRules: [String: CategoryAssignment] = [:]
    var businessTypeRules: [String: CategoryAssignment] = [:]
    // Preserve display casing for rule management UI.
    var merchantLabels: [String: String] = [:]
    var businessTypeLabels: [String: String] = [:]
    // Tracks remote rule IDs by canonical fingerprint so background sync can distinguish
    // local deletions from rules created on another device.
    var syncedRuleIDs: [String: Int64]?
    var syncedRules: [String: ClassificationRuleResponseDTO]?
    var syncAccountID: Int64?
    var pendingBankAccountName: String?
    var pendingBankAccountLink: Bool?

    var ruleCount: Int {
        let general = merchantRules.count + businessTypeRules.count
        return general + (counterpartyRules?.count ?? 0) + (amountRules?.count ?? 0) + (identifierRules?.count ?? 0)
    }

    mutating func restoreEdits(from previous: Self) {
        // Undo affects user edits only. Keep the latest account binding and remote baseline.
        bookingOverrides = previous.bookingOverrides
        corrections = previous.corrections
        counterpartyRules = previous.counterpartyRules
        identifierRules = previous.identifierRules
        amountRules = previous.amountRules
        merchantRules = previous.merchantRules
        businessTypeRules = previous.businessTypeRules
        merchantLabels = previous.merchantLabels
        businessTypeLabels = previous.businessTypeLabels
    }

    mutating func migrateMerchantNames() {
        let old = "exótica feinkost"
        let current = "exotica feinkost"
        guard merchantRules[current] == nil, let assignment = merchantRules.removeValue(forKey: old) else { return }
        merchantRules[current] = assignment
        merchantLabels.removeValue(forKey: old)
        merchantLabels[current] = "Exotica Feinkost"
    }

    static func load(_ file: URL) throws -> Self {
        guard FileManager.default.fileExists(atPath: file.path) else { return Self() }
        var profile = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
        profile.migrateMerchantNames()
        return profile
    }

    func save(_ file: URL) throws {
        var directory = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try JSONEncoder().encode(self).write(to: file, options: [.atomic, .completeFileProtection])
    }
}

struct CategorizedBooking: Identifiable, Equatable, Sendable {
    let key: String
    let booking: DKBBooking
    let detectedMerchant: String?
    let extractedBusiness: String?
    let businessType: String?
    let resolution: CategorizationResolution?
    var personHint: String?
    var recognitionSuggestion: MerchantCorrection?

    var id: String { key }

    var displayMerchant: String? {
        detectedMerchant ?? extractedBusiness
    }

    var isExtractedOnly: Bool {
        detectedMerchant == nil && extractedBusiness != nil
    }
}

struct CategorySuggestion: Identifiable, Equatable, Sendable {
    let assignment: CategoryAssignment
    let reason: String

    var id: CategoryAssignment { assignment }
}

enum TransactionCategorizer {
    static let reviewRecommendedMerchants: Set<String> = [
        "amazon", "ebay", "kleinanzeigen", "bargeldabhebung am geldautomaten",
    ]

    static let reviewRecommendedTypes: Set<String> = [
        "onlinehandel", "bargeld",
    ]

    static func deduplicatedSharedBudgetItems(from items: [BudgetItemResponse]) -> [BudgetItemResponse] {
        var latestByRoot: [Int64: BudgetItemResponse] = [:]
        for item in items where !item.categoryCorrection {
            guard let stableId = item.stableCategorizationId else { continue }
            if let existing = latestByRoot[stableId] {
                let existingOpen = existing.endDate == nil
                let itemOpen = item.endDate == nil
                let shouldReplace: Bool
                if itemOpen != existingOpen {
                    shouldReplace = itemOpen
                } else if item.startDate != existing.startDate {
                    shouldReplace = item.startDate > existing.startDate
                } else {
                    shouldReplace = (item.id ?? 0) > (existing.id ?? 0)
                }
                if shouldReplace {
                    latestByRoot[stableId] = item
                }
            } else {
                latestByRoot[stableId] = item
            }
        }
        return latestByRoot.values.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    static func normalizedKey(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func defaultScope(merchant: String?, businessType: String?) -> CategorizationScope {
        if let merchant {
            let normalizedMerchant = normalizedKey(merchant)
            if reviewRecommendedMerchants.contains(normalizedMerchant) {
                return .singleBooking
            }
            if let businessType, reviewRecommendedTypes.contains(normalizedKey(businessType)) {
                return .singleBooking
            }
            if MerchantDetector.businessType(for: merchant) == "Behörde",
                let businessType, businessType != "Behörde"
            {
                return .businessType
            }
            return .merchant
        }
        return .singleBooking
    }

    static func bookingKeys(for bookings: [DKBBooking]) -> [String] {
        var seen: [DKBBooking: Int] = [:]
        return bookings.map { booking in
            if let id = booking.ledgerID { return id.uuidString }
            let occurrence = seen[booking, default: 0]
            seen[booking] = occurrence + 1
            return "\(booking.date)|\(booking.cents)|\(booking.details)|#\(occurrence)"
        }
    }

    static func correctionKey(_ booking: DKBBooking) -> String {
        let parts = booking.details.split(whereSeparator: { $0.isNewline || $0 == "·" })
        let party = MerchantDetector.counterparty(booking.details)
        let first = normalizedKey(String(party)).split(whereSeparator: { !$0.isLetter }).first
        let processors = ["paypal", "klarna", "mollie", "sumup", "adyen", "stripe", "buckaroo"]
        if first == nil || processors.contains(String(first ?? "")) || parts.count == 1 && party.count < 5 {
            return booking.ledgerID?.uuidString ?? normalizedKey(booking.details)
        }
        let base = party.prefix { $0 != "/" }
        return normalizedKey(String(base)).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }

    static func evaluate(
        bookings: [DKBBooking],
        profile: CategorizationProfile,
        categories: [CategoryResponse]? = nil,
        budgets: [BudgetItemResponse] = [],
        persons: [PersonResponse] = [],
        accounts: [BankAccountResponse] = []
    ) -> [CategorizedBooking] {
        let catalog = categories.map { values in
            Dictionary(uniqueKeysWithValues: values.compactMap { category in category.id.map { ($0, category) } })
        }
        let learning = MerchantLearning(profile.corrections ?? [:])
        let keys = bookingKeys(for: bookings)
        return zip(keys, bookings).map { key, booking in
            let correction = profile.corrections?[correctionKey(booking)]
            let detected = correction?.name ?? MerchantDetector.displayName(for: booking)
            let extracted = detected == nil ? MerchantDetector.extractedBusiness(in: booking.details) : nil
            let merchant = detected ?? extracted
            let type = correction?.type ?? MerchantDetector.businessType(for: booking, merchantName: merchant)
            let resolution = resolve(
                key: key,
                merchant: merchant,
                booking: booking,
                businessType: type,
                profile: profile,
                categories: catalog,
                budgets: budgets
            )
            let person = booking.fairsharePerson(persons, accounts: accounts)
            return CategorizedBooking(
                key: key,
                booking: booking,
                detectedMerchant: detected,
                extractedBusiness: extracted,
                businessType: type,
                resolution: resolution,
                personHint: person,
                recognitionSuggestion: correction == nil && person == nil
                    ? learning.suggest(
                        booking, detected: detected, extracted: extracted, type: type
                    ) : nil
            )
        }
    }

    static func resolve(
        key: String,
        merchant: String?,
        booking: DKBBooking,
        businessType: String?,
        profile: CategorizationProfile,
        categories: [Int64: CategoryResponse]? = nil,
        budgets: [BudgetItemResponse] = []
    ) -> CategorizationResolution? {
        func allowed(_ assignment: CategoryAssignment, includeRefunds: Bool = false) -> Bool {
            guard let categories, !assignment.isIgnored else { return true }
            if includeRefunds, booking.cents > 0,
                assignment.matches(.expense, categories: categories, budgets: budgets)
            {
                return true
            }
            return booking.cents != 0
                && assignment.matches(
                    booking.cents < 0 ? .expense : .income, categories: categories, budgets: budgets
                )
        }
        if let override = profile.bookingOverrides[key] {
            return CategorizationResolution(assignment: override, source: .manual)
        }
        if let merchant, let rule = profile.amountRules?[MerchantAmountRule.key(merchant, booking.cents)], allowed(rule.assignment) {
            return CategorizationResolution(assignment: rule.assignment, source: .merchantAmount)
        }
        if let iban = booking.counterpartyIBAN, let assignment = profile.identifierRules?["IBAN:" + iban], allowed(assignment) {
            return CategorizationResolution(assignment: assignment, source: .account)
        }
        if let creditor = booking.creditorID, let assignment = profile.identifierRules?["ID:" + creditor], allowed(assignment) {
            return CategorizationResolution(assignment: assignment, source: .creditor)
        }
        if let party = booking.partyRuleKey, let assignment = profile.counterpartyRules?[party] {
            return CategorizationResolution(assignment: assignment, source: .counterparty)
        }
        if let merchant, let assignment = profile.merchantRules[normalizedKey(merchant)], allowed(assignment) {
            return CategorizationResolution(assignment: assignment, source: .merchant)
        }
        if let businessType, let assignment = profile.businessTypeRules[normalizedKey(businessType)],
            allowed(assignment, includeRefunds: true)
        {
            return CategorizationResolution(assignment: assignment, source: .businessType)
        }
        return nil
    }

    static func apply(
        assignment: CategoryAssignment,
        scope: CategorizationScope,
        to item: CategorizedBooking,
        in profile: inout CategorizationProfile
    ) {
        guard scope != .singleBooking, let key = ruleKey(scope, item) else {
            profile.bookingOverrides[item.key] = assignment
            return
        }
        storeRule(assignment, scope: scope, key: key, item: item, profile: &profile)
        profile.bookingOverrides.removeValue(forKey: item.key)
        if resolved(item, profile)?.assignment != assignment { profile.bookingOverrides[item.key] = assignment }
    }

    private static func storeRule(
        _ assignment: CategoryAssignment, scope: CategorizationScope, key: String,
        item: CategorizedBooking, profile: inout CategorizationProfile
    ) {
        switch scope {
        case .singleBooking: return
        case .counterparty:
            if profile.counterpartyRules == nil { profile.counterpartyRules = [:] }
            profile.counterpartyRules?[key] = assignment
        case .account, .creditor:
            if profile.identifierRules == nil { profile.identifierRules = [:] }
            profile.identifierRules?[key] = assignment
        case .merchantAmount:
            if profile.amountRules == nil { profile.amountRules = [:] }
            profile.amountRules?[key] = MerchantAmountRule(
                merchant: item.displayMerchant ?? "", cents: item.booking.cents, assignment: assignment
            )
        case .merchant:
            profile.merchantRules[key] = assignment
            profile.merchantLabels[key] = item.displayMerchant
        case .businessType:
            profile.businessTypeRules[key] = assignment
            profile.businessTypeLabels[key] = item.businessType
        }
    }

    static func resolved(
        _ item: CategorizedBooking, _ profile: CategorizationProfile,
        categories: [Int64: CategoryResponse]? = nil, budgets: [BudgetItemResponse] = []
    ) -> CategorizationResolution? {
        resolve(
            key: item.key, merchant: item.displayMerchant, booking: item.booking, businessType: item.businessType,
            profile: profile, categories: categories, budgets: budgets)
    }

    private static func ruleKey(_ scope: CategorizationScope, _ item: CategorizedBooking) -> String? {
        switch scope {
        case .singleBooking: return nil
        case .counterparty: return item.booking.partyRuleKey
        case .account: return item.booking.counterpartyIBAN.map { "IBAN:" + $0 }
        case .creditor: return item.booking.creditorID.map { "ID:" + $0 }
        case .merchantAmount: return item.displayMerchant.map { MerchantAmountRule.key($0, item.booking.cents) }
        case .merchant: return item.displayMerchant.map(normalizedKey)
        case .businessType: return item.businessType.map(normalizedKey)
        }
    }

    static func apply(
        assignment: CategoryAssignment,
        to items: [CategorizedBooking],
        in profile: inout CategorizationProfile
    ) {
        for item in items {
            profile.bookingOverrides[item.key] = assignment
        }
    }

    static func clearOverride(for item: CategorizedBooking, in profile: inout CategorizationProfile) {
        profile.bookingOverrides.removeValue(forKey: item.key)
    }

    static func clearOverrides(for items: [CategorizedBooking], in profile: inout CategorizationProfile) {
        for item in items {
            profile.bookingOverrides.removeValue(forKey: item.key)
        }
    }

    static func otherMatchingCount(
        for item: CategorizedBooking,
        scope: CategorizationScope,
        in allItems: [CategorizedBooking],
        profile: CategorizationProfile
    ) -> Int {
        guard let key = ruleKey(scope, item) else { return 0 }
        var proposed = profile
        apply(assignment: .ignored, scope: scope, to: item, in: &proposed)
        let source: CategorizationSource
        switch scope {
        case .singleBooking: return 0
        case .counterparty: source = .counterparty
        case .merchantAmount: source = .merchantAmount
        case .account: source = .account
        case .creditor: source = .creditor
        case .merchant: source = .merchant
        case .businessType: source = .businessType
        }
        return allItems.filter {
            $0.key != item.key && $0.booking.cents.signum() == item.booking.cents.signum()
                && ruleKey(scope, $0) == key && resolved($0, proposed)?.source == source
        }.count
    }

    private static let businessTypeKeywords: [String: [String]] = [
        "supermarkt": ["lebensmittel", "einkauf", "einkaufen", "supermarkt", "haushalt", "verpflegung", "nahrung", "essen"],
        "getränkehandel": ["lebensmittel", "getränke", "getraenke", "einkauf", "haushalt"],
        "bäckerei": ["lebensmittel", "bäcker", "baecker", "einkauf", "frühstück", "haushalt"],
        "hofladen": ["lebensmittel", "einkauf", "haushalt"],
        "feinkost": ["lebensmittel", "einkauf", "haushalt"],
        "metzgerei": ["lebensmittel", "einkauf", "haushalt"],
        "rösterei": ["lebensmittel", "kaffee", "einkauf", "genuss", "haushalt"],
        "kochbox": ["lebensmittel", "essen", "haushalt"],
        "restaurant": ["weggehen", "essen gehen", "restaurant", "ausgehen", "gastronomie", "freizeit"],
        "café": ["weggehen", "café", "cafe", "kaffee", "ausgehen", "freizeit", "essen gehen"],
        "lieferdienst": ["weggehen", "essen gehen", "lieferdienst", "essen", "freizeit"],
        "tankstelle": ["tanken", "auto", "benzin", "kraftstoff", "mobilität", "mobilitaet", "kfz", "fahrzeug"],
        "raststätte": ["tanken", "auto", "reise", "urlaub", "mobilität", "weggehen"],
        "autowäsche": ["auto", "kfz", "fahrzeug", "mobilität"],
        "autoservice": ["auto", "kfz", "werkstatt", "fahrzeug", "mobilität"],
        "ladestation": ["tanken", "laden", "auto", "mobilität", "strom"],
        "parken": ["parken", "parkgebühren", "parkgebuehren", "parkplatz", "parkhaus", "auto", "mobilität", "kfz"],
        "automobilclub": ["auto", "adac", "kfz", "versicherung", "mobilität"],
        "bus & bahn": ["mobilität", "mobilitaet", "bahn", "öpnv", "oepnv", "verkehr", "ticket", "nahverkehr"],
        "mobilität": ["mobilität", "mobilitaet", "verkehr", "transport"],
        "carsharing": ["mobilität", "auto", "carsharing"],
        "fahrdienst": ["mobilität", "taxi", "uber", "weggehen"],
        "autovermietung": ["urlaub", "reise", "reisen", "mietwagen", "mobilität"],
        "fluggesellschaft": ["urlaub", "reise", "reisen", "flug", "ferien"],
        "reise": ["urlaub", "reise", "reisen", "ferien"],
        "unterkunft": ["urlaub", "reise", "reisen", "hotel", "übernachtung", "ferien"],
        "drogerie": ["drogerie", "haushalt", "pflege", "hygiene", "lebensmittel"],
        "kosmetik": ["drogerie", "kosmetik", "pflege", "haushalt"],
        "schreibwaren": ["schreibwaren", "bürobedarf", "schulbedarf", "schule", "büro"],
        "friseur": ["friseur", "barber", "barbier", "pflege", "körperpflege", "kleidung"],
        "apotheke": ["gesundheit", "apotheke", "medizin", "arzt", "vorsorge"],
        "optiker": ["gesundheit", "brille", "optiker"],
        "hörakustik": ["gesundheit", "arzt"],
        "krankenkasse": ["gesundheit", "krankenkasse", "versicherung", "vorsorge"],
        "versicherung": ["versicherung", "versicherungen", "rechtsschutz", "haftpflicht", "hausrat", "kfz", "vorsorge"],
        "energie": ["strom", "gas", "energie", "nebenkosten", "heizung", "wohnen"],
        "versorgung": ["strom", "wasser", "gas", "nebenkosten", "stadtwerke", "wohnen"],
        "wohnen": ["wohnen", "miete", "haus", "wohnung", "nebenkosten"],
        "einrichtung": ["wohnen", "einrichtung", "möbel", "moebel", "haushalt", "wohnung"],
        "baumarkt": ["wohnen", "haus", "garten", "baumarkt", "renovierung", "haushalt"],
        "garten & blumen": ["garten", "blumen", "wohnen", "haus", "geschenke"],
        "telefon & internet": ["internet", "telefon", "handy", "mobilfunk", "kommunikation", "medien"],
        "rundfunkbeitrag": ["rundfunk", "gez", "medien", "wohnen", "nebenkosten"],
        "streaming": ["streaming", "abos", "abo", "abonnements", "medien", "entertainment", "freizeit"],
        "digitaldienste": ["abos", "abo", "abonnements", "digital", "software", "medien", "kommunikation"],
        "hosting": ["digital", "internet", "software", "abos"],
        "gaming": ["freizeit", "gaming", "spiele", "hobby", "entertainment"],
        "museum": ["freizeit", "kultur", "museum", "weggehen", "ausgehen", "urlaub"],
        "kino": ["freizeit", "kino", "weggehen", "ausgehen", "kultur"],
        "freizeit": ["freizeit", "ausflug", "ausgehen", "weggehen", "hobby"],
        "fitness": ["sport", "fitness", "gesundheit", "freizeit"],
        "mode": ["kleidung", "mode", "shopping", "bekleidung"],
        "sportgeschäft": ["sport", "kleidung", "freizeit", "hobby"],
        "elektronik": ["elektronik", "technik", "computer", "hardware", "elektrogeräte", "anschaffungen", "haushalt"],
        "buchhandlung": ["bücher", "buecher", "freizeit", "bildung", "geschenke"],
        "spielwaren": ["kinder", "spielzeug", "geschenke", "familie"],
        "kinderbedarf": ["kinder", "familie", "baby"],
        "secondhand": ["secondhand", "kleidung", "bekleidung"],
        "babybedarf": ["kinder", "baby", "familie"],
        "tierarzt": ["tiere", "haustier", "tierarzt", "hund", "katze"],
        "tierbedarf": ["tiere", "haustier", "futter", "hund", "katze"],
        "post & paket": ["post", "porto", "versand", "haushalt"],
        "finanzdienstleistung": ["bank", "finanzen", "kredit", "sparen"],
        "kita & betreuung": [
            "kita", "kitagebühren", "kitagebuehren", "kindergarten", "betreuung", "kinderbetreuung", "ogs", "hort", "kinder", "familie",
        ],
        "steuern": ["steuer", "steuern", "grundsteuer", "kfz", "abgaben", "wohnen", "nebenkosten"],
        "behörde": [
            "steuer", "steuern", "grundsteuer", "kita", "kindergarten", "müll", "muell", "abgaben", "gebühren", "gebuehren", "stadt",
            "wohnen", "nebenkosten", "kinder", "kindergeld",
        ],
    ]

    private static func normalizedSearchText(_ text: String) -> String {
        text.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "de_DE"))
    }

    private static func searchWords(_ text: String) -> [String] {
        normalizedSearchText(text)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    private static func suggestionKeywords(for item: CategorizedBooking, type: String) -> [String]? {
        if type == "Versicherung", normalizedSearchText(item.booking.details).contains("reisekrankenvers") {
            return ["reisekranken", "auslandskranken", "reiseversicherung", "krankenversicherung", "versicherung"]
        }
        guard type == "Behörde", item.booking.cents > 0 else { return businessTypeKeywords[normalizedKey(type)] }
        switch item.displayMerchant {
        case "Agentur für Arbeit", "Bundesagentur für Arbeit": return ["arbeitslosengeld"]
        case "Familienkasse": return ["kindergeld", "kinderzuschlag"]
        case "Jobcenter": return ["bürgergeld", "buergergeld"]
        case "Deutsche Rentenversicherung": return ["rente"]
        case "Wohngeldstelle": return ["wohngeld"]
        case "Elterngeldstelle": return ["elterngeld"]
        case "Landesamt für Besoldung und Versorgung": return ["besoldung", "gehalt"]
        default: return nil
        }
    }

    static func suggestions(
        for item: CategorizedBooking,
        in allItems: [CategorizedBooking],
        categories: [CategoryResponse],
        sharedBudgetItems: [BudgetItemResponse],
        history: AssignmentHistory? = nil,
        limit: Int = 3
    ) -> [CategorySuggestion] {
        let preferredType: BudgetItemType = item.booking.cents < 0 ? .expense : .income
        let deduplicatedItems = deduplicatedSharedBudgetItems(from: sharedBudgetItems)
        var scores: [CategoryAssignment: (score: Int, reason: String)] = [:]

        func record(_ assignment: CategoryAssignment, score: Int, reason: String) {
            guard score > (scores[assignment]?.score ?? Int.min) else { return }
            scores[assignment] = (score, reason)
        }

        let prior = history ?? AssignmentHistory(allItems.filter { $0.key != item.key })
        // 1. Learn from user's own assignments on other bookings with the same merchant or business type.
        if let merchant = item.displayMerchant {
            let target = normalizedKey(merchant)
            let counts = prior.merchants[target] ?? [:]
            for (assignment, count) in counts {
                let reason =
                    count == 1
                    ? "Wie 1 andere „\(merchant)“-Buchung"
                    : "Wie \(count) andere „\(merchant)“-Buchungen"
                record(assignment, score: 120 + min(count * 10, 40), reason: reason)
            }
        }

        if let type = item.businessType {
            let target = normalizedKey(type)
            let counts = prior.types[target] ?? [:]
            for (assignment, count) in counts {
                let reason =
                    count == 1
                    ? "Wie 1 andere \(type)-Buchung"
                    : "Wie \(count) andere \(type)-Buchungen"
                record(assignment, score: 95 + min(count * 8, 32), reason: reason)
            }
        }

        // 2. Direct merchant-name or booking-text match against budget items and categories.
        let merchantWords = Set(item.displayMerchant.map(searchWords) ?? []).filter { $0.count >= 3 }
        let detailWords = Set(searchWords(item.booking.details)).filter { $0.count >= 4 }
        let categoryById = Dictionary(
            uniqueKeysWithValues: categories.compactMap { cat in
                cat.id.map { ($0, cat) }
            })

        for budgetItem in deduplicatedItems where budgetItem.type == preferredType {
            guard let stableId = budgetItem.stableCategorizationId else { continue }
            let itemWords = Set(searchWords(budgetItem.name)).filter { $0.count >= 3 }
            let parent = budgetItem.categoryId.flatMap { categoryById[$0] }
            let assignment = CategoryAssignment.budgetItem(
                id: stableId,
                name: budgetItem.name,
                categoryId: budgetItem.categoryId,
                categoryName: parent?.name
            )
            if !merchantWords.isEmpty, !merchantWords.isDisjoint(with: itemWords) {
                record(assignment, score: 110, reason: "Passt zu „\(item.displayMerchant ?? budgetItem.name)“")
            } else if !itemWords.isEmpty, itemWords.allSatisfy({ detailWords.contains($0) }) {
                record(assignment, score: 90, reason: "Im Buchungstext erkannt")
            }
        }

        func addSemanticMatches() {
            // 3. Semantic match from detected business type to budget items and categories.
            if let type = item.businessType,
                let keywords = suggestionKeywords(for: item, type: type)
            {
                let normalizedKeywords = keywords.map(normalizedSearchText)
                for budgetItem in deduplicatedItems where budgetItem.type == preferredType {
                    guard let stableId = budgetItem.stableCategorizationId else { continue }
                    let normalizedName = normalizedSearchText(budgetItem.name)
                    if let matchIndex = normalizedKeywords.firstIndex(where: { normalizedName.contains($0) }) {
                        let parent = budgetItem.categoryId.flatMap { categoryById[$0] }
                        let assignment = CategoryAssignment.budgetItem(
                            id: stableId,
                            name: budgetItem.name,
                            categoryId: budgetItem.categoryId,
                            categoryName: parent?.name
                        )
                        let score = 80 - min(matchIndex * 4, 24)
                        record(assignment, score: score, reason: "Passt zu Branche „\(type)“")
                    }
                }

                for category in categories where category.type == preferredType {
                    guard let categoryId = category.id else { continue }
                    let normalizedName = normalizedSearchText(category.name)
                    if let matchIndex = normalizedKeywords.firstIndex(where: { normalizedName.contains($0) }) {
                        let assignment = CategoryAssignment.category(id: categoryId, name: category.name)
                        let score = 70 - min(matchIndex * 4, 24)
                        record(assignment, score: score, reason: "Passt zu Branche „\(type)“")
                    }
                }
            }
        }
        addSemanticMatches()

        return
            scores
            .filter { $0.key.matches(preferredType, categories: categoryById, budgets: deduplicatedItems) }
            .sorted { lhs, rhs in
                if lhs.value.score != rhs.value.score {
                    return lhs.value.score > rhs.value.score
                }
                return lhs.key.displayName(using: categories, budgetItems: deduplicatedItems)
                    < rhs.key.displayName(using: categories, budgetItems: deduplicatedItems)
            }
            .prefix(limit)
            .map { CategorySuggestion(assignment: $0.key, reason: $0.value.reason) }
    }
}

private struct MerchantLearning {
    fileprivate let personal: MerchantIndex
    private var types: [String: Set<String>] = [:]
    private var evidence: [String: [String: Set<String>]] = [:]

    init(_ corrections: [String: MerchantCorrection]) {
        var pairs: [(String, String)] = []
        for (key, edit) in corrections {
            let name = MerchantIndex.clean(edit.name)
            guard !name.isEmpty else { continue }
            if UUID(uuidString: key) == nil && !key.contains("\n") && !key.contains("·") {
                pairs.append((key, edit.name))
            }
            pairs.append((edit.name, edit.name))
            guard let type = edit.type else { continue }
            types[name, default: []].insert(type)
            for word in Self.words(edit.name) {
                evidence[word, default: [:]][type, default: []].insert(name)
            }
        }
        personal = MerchantIndex(pairs)
    }

    private static func words(_ name: String) -> [String] {
        name.split(whereSeparator: { !$0.isLetter }).map { MerchantIndex.clean(String($0)) }
            .filter { $0.count >= 6 && !["deutschland", "gesellschaft", "services", "payments"].contains($0) }
    }

    func suggest(_ booking: DKBBooking, detected: String?, extracted: String?, type: String?) -> MerchantCorrection? {
        let party = MerchantDetector.counterparty(booking.details)
        guard !party.isEmpty else { return nil }
        let learned = personal.match(party)
        if learned == nil, detected == "Dola Pinet" {
            return MerchantCorrection(name: "La Pineta", type: "Restaurant")
        }
        let candidate = learned ?? detected ?? MerchantDetector.identityIndex.match(party)
        if candidate == nil, extracted == nil,
            let hint = MerchantDetector.providerSuggestion(booking.details)
        {
            return MerchantCorrection(name: hint.name, type: hint.type ?? type)
        }
        let name = candidate ?? extracted ?? party
        let confirmed = types[MerchantIndex.clean(name)] ?? []
        let hints = Set(
            Self.words(name).compactMap { word -> String? in
                guard let votes = evidence[word], votes.count == 1, let vote = votes.first,
                    vote.value.count >= 2
                else { return nil }
                return vote.key
            })
        let changed = candidate != nil && candidate != (detected ?? extracted)
        let inferred = confirmed.count == 1 ? confirmed.first : nil
        let proposed =
            inferred ?? (changed ? MerchantDetector.businessType(for: name) : type)
            ?? (hints.count == 1 ? hints.first : nil)
        guard changed || (proposed != nil && proposed != type) else { return nil }
        return MerchantCorrection(name: name, type: proposed)
    }
}

#if DEBUG
struct MerchantReviewQueue {
    struct Group: Identifiable {
        let id: String
        let rows: [CategorizedBooking]
        let name: String
        let type: String?
        let uncertain: Bool
        // A raw counterparty is editable, but must never qualify for batch confirmation.
        var prefilledName: String {
            if !name.isEmpty { return name }
            let candidates = Set(rows.compactMap { $0.displayMerchant }.filter { !$0.isEmpty })
            if candidates.count == 1 { return candidates.first ?? "" }
            guard candidates.isEmpty else { return "" }
            let parties = Set(rows.map { MerchantDetector.counterparty($0.booking.details) })
            return parties.count == 1 ? parties.first ?? "" : ""
        }
        var ready: Bool { !name.isEmpty && type != nil }
        var keys: Set<String> { Set(rows.map { TransactionCategorizer.correctionKey($0.booking) }) }
        var priority: Int { rows.count * (uncertain ? 2 : 1) }
    }

    var groups: [Group] = []
    var confirmedNames = 0
    var confirmedTypes = 0

    init(_ items: [CategorizedBooking], profile: CategorizationProfile) {
        let byKey = Dictionary(grouping: items.filter { $0.personHint == nil }) { TransactionCategorizer.correctionKey($0.booking) }
        var buckets: [String: [CategorizedBooking]] = [:]
        for (key, rows) in byKey where !key.isEmpty {
            let edit = profile.corrections?[key]
            if edit != nil { confirmedNames += rows.count }
            if edit?.type != nil {
                confirmedTypes += rows.count
                continue
            }
            // Merge only consistent identities. Processor-specific IDs stay separate.
            let names = Set(rows.map { $0.recognitionSuggestion?.name ?? $0.displayMerchant ?? "" })
            let types = Set(rows.map { $0.recognitionSuggestion?.type ?? $0.businessType ?? "" })
            let name = names.first ?? ""
            let stem = key.split(separator: " ").filter { !$0.allSatisfy(\.isNumber) }.joined(separator: " ")
            let shared = rows.allSatisfy { $0.detectedMerchant != nil } ? name.lowercased() : stem
            let merge =
                UUID(uuidString: key) == nil && !key.contains("\n") && !key.contains("·")
                && shared.count >= 4 && names.count == 1 && types.count == 1 && edit == nil
            let bucket = merge ? "group|\(shared)|\(types.first ?? "")|\(name.lowercased())" : "key|\(key)"
            buckets[bucket, default: []] += rows
        }
        for (id, values) in buckets {
            let rows = values.sorted { $0.key < $1.key }
            let names = Set(rows.map { $0.recognitionSuggestion?.name ?? $0.displayMerchant ?? "" })
            let types = Set(rows.map { $0.recognitionSuggestion?.type ?? $0.businessType ?? "" })
            let type = types.count == 1 ? types.first : nil
            groups.append(
                Group(
                    id: id, rows: rows, name: names.count == 1 ? names.first ?? "" : "",
                    type: type == "" ? nil : type,
                    uncertain: rows.contains { $0.recognitionSuggestion != nil || $0.detectedMerchant == nil || $0.businessType == nil }))
        }
        groups.sort { $0.priority == $1.priority ? $0.id < $1.id : $0.priority > $1.priority }
    }

    func batch(_ selected: Set<String>) -> [String: MerchantCorrection] {
        var edits: [String: MerchantCorrection] = [:]
        for group in groups where selected.contains(group.id) && group.ready {
            for key in group.keys { edits[key] = MerchantCorrection(name: group.name, type: group.type) }
        }
        return edits
    }
}
#endif

#if DEBUG
struct MerchantExample: Codable, Equatable, Hashable, Sendable {
    let descriptor: String
    let predictedMerchant: String?
    let predictedType: String?
    let merchant: String
    let businessType: String?
    let merchantDecision: String
    let typeDecision: String
    let modelVersion: String
    let merchantSimilarity: Double?

    // Keep only words from the counterparty field. Free text can still contain names.
    static func scrub(_ value: String?) -> String? {
        guard let value, !value.contains("@"), !value.contains("://"),
            value.range(
                of: #"[A-Za-z]{2}[\s-]*\d{2}(?:[\s-]*[A-Za-z0-9]){10,}"#,
                options: .regularExpression) == nil
        else { return nil }
        let words = value.split(whereSeparator: { !$0.isLetter }).prefix(8).joined(separator: " ")
        return words.isEmpty ? nil : String(words.prefix(80))
    }

    static func decision(_ prediction: String?, _ confirmed: String?) -> String {
        guard let confirmed else { return "unconfirmed" }
        guard let prediction else { return "provided" }
        return prediction == confirmed ? "accepted" : "corrected"
    }
}

extension CategorizationProfile {
    var examples: [MerchantExample] {
        let unique = Set((corrections ?? [:]).values.compactMap(\.training))
        return unique.sorted { ($0.merchant, $0.descriptor) < ($1.merchant, $1.descriptor) }
    }

    mutating func record(_ edits: [String: MerchantCorrection], items: [CategorizedBooking]) {
        let learning = MerchantLearning(corrections ?? [:])
        var updated = corrections ?? [:]
        let rows = Dictionary(grouping: items) { TransactionCategorizer.correctionKey($0.booking) }
        for (key, edit) in edits {
            var result = edit
            if let item = rows[key]?.first, item.personHint == nil,
                let descriptor = MerchantExample.scrub(MerchantDetector.counterparty(item.booking.details)),
                let name = MerchantExample.scrub(edit.name)
            {
                let party = MerchantDetector.counterparty(item.booking.details)
                let existing = updated[key]?.training
                let prediction = item.recognitionSuggestion?.name ?? item.displayMerchant
                let industry = item.recognitionSuggestion?.type ?? item.businessType
                let match =
                    learning.personal.scoredMatch(party)
                    ?? (item.detectedMerchant == nil ? MerchantDetector.identityIndex.scoredMatch(party) : nil)
                let originalName = existing == nil ? MerchantExample.scrub(prediction) : existing?.predictedMerchant
                let originalType = existing == nil ? MerchantExample.scrub(industry) : existing?.predictedType
                let type = MerchantExample.scrub(edit.type)
                result.training = MerchantExample(
                    descriptor: existing?.descriptor ?? descriptor,
                    predictedMerchant: originalName, predictedType: originalType,
                    merchant: name, businessType: type,
                    merchantDecision: MerchantExample.decision(originalName, name),
                    typeDecision: MerchantExample.decision(originalType, type),
                    modelVersion: existing?.modelVersion ?? "swift-tfidf-1+rules-1",
                    merchantSimilarity: existing == nil
                        ? (match?.name == prediction ? match?.similarity : nil)
                        : existing?.merchantSimilarity
                )
            }
            updated[key] = result
        }
        corrections = updated
    }
}
#endif

extension DKBBooking {
    var partyName: String? {
        let raw = statementParty ?? MerchantDetector.counterparty(details)
        let name = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard name.contains(where: \.isLetter), cents != 0 else { return nil }
        return name
    }

    var partyRuleKey: String? {
        partyName.map { (cents > 0 ? "in:" : "out:") + $0.lowercased() }
    }

    func fairsharePerson(_ people: [PersonResponse], accounts: [BankAccountResponse]) -> String? {
        if let iban = counterpartyIBAN {
            let compact = iban.filter { !$0.isWhitespace }.uppercased()
            let matches = accounts.filter { $0.normalizedIBAN == compact }
            if !matches.isEmpty {
                guard matches.count == 1, let id = matches.first?.ownerId,
                    let person = people.first(where: { $0.id == id })
                else { return nil }
                return "Fairshare · " + person.name + " (IBAN)"
            }
        }
        guard let partyName else { return nil }
        func words(_ name: String) -> [String] {
            name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).sorted()
        }
        let parts = words(partyName)
        guard parts.count >= 2 else { return nil }
        let matches = people.filter { words($0.name) == parts }
        guard matches.count == 1, let person = matches.first else { return nil }
        return "Möglicherweise " + person.name + " (Namensgleichheit)"
    }
}

enum RuleKey: Hashable {
    case party(String)
    case identifier(String)
    case amount(String)
    case merchant(String)
    case business(String)
}

extension CategorizationProfile {
    mutating func setTarget(_ target: CategoryAssignment?, for rule: RuleKey) {
        switch rule {
        case .party(let key): counterpartyRules?[key] = target
        case .identifier(let key): identifierRules?[key] = target
        case .amount(let key):
            guard let old = amountRules?[key] else { return }
            amountRules?[key] = target.map { MerchantAmountRule(merchant: old.merchant, cents: old.cents, assignment: $0) }
        case .merchant(let key):
            merchantRules[key] = target
            if target == nil { merchantLabels[key] = nil }
        case .business(let key):
            businessTypeRules[key] = target
            if target == nil { businessTypeLabels[key] = nil }
        }
    }

    mutating func detachBudgetItem(_ id: Int64) -> Bool {
        func matches(_ target: CategoryAssignment) -> Bool {
            if case let .budgetItem(itemID, _, _, _) = target { return itemID == id }
            return false
        }
        let count = bookingOverrides.count + ruleCount
        bookingOverrides = bookingOverrides.filter { !matches($0.value) }
        for (key, value) in counterpartyRules ?? [:] where matches(value) { setTarget(nil, for: .party(key)) }
        for (key, value) in identifierRules ?? [:] where matches(value) { setTarget(nil, for: .identifier(key)) }
        for (key, value) in amountRules ?? [:] where matches(value.assignment) { setTarget(nil, for: .amount(key)) }
        for (key, value) in merchantRules where matches(value) { setTarget(nil, for: .merchant(key)) }
        for (key, value) in businessTypeRules where matches(value) { setTarget(nil, for: .business(key)) }
        return count != bookingOverrides.count + ruleCount
    }
}
