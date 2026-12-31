// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class TransactionCategorizerTests: XCTestCase {
    private let groceries = CategoryAssignment.category(id: 1, name: "Lebensmittel")
    private let dining = CategoryAssignment.category(id: 2, name: "Essen gehen")
    private let gifts = CategoryAssignment.category(id: 3, name: "Geschenke")

    func testPriorityOrderManualOverMerchantOverBusinessType() {
        let bookings = [
            DKBBooking(date: "2026-10-01", details: "Kartenzahlung\nREWE.123/DE", cents: -4250),
            DKBBooking(date: "2026-10-02", details: "Kartenzahlung\nEDEKA.456/DE", cents: -1890),
            DKBBooking(date: "2026-10-03", details: "Kartenzahlung\nREWE.999/DE", cents: -2500),
        ]

        var profile = CategorizationProfile()
        let initial = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertTrue(initial.allSatisfy { $0.resolution == nil })

        // Business-type rule applies to all supermarkets
        TransactionCategorizer.apply(assignment: groceries, scope: .businessType, to: initial[0], in: &profile)
        let afterType = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(afterType[0].resolution, CategorizationResolution(assignment: groceries, source: .businessType))
        XCTAssertEqual(afterType[1].resolution, CategorizationResolution(assignment: groceries, source: .businessType))
        XCTAssertEqual(afterType[2].resolution, CategorizationResolution(assignment: groceries, source: .businessType))

        // Merchant rule overrides business-type rule for REWE only
        TransactionCategorizer.apply(assignment: dining, scope: .merchant, to: afterType[0], in: &profile)
        let afterMerchant = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(afterMerchant[0].resolution, CategorizationResolution(assignment: dining, source: .merchant))
        XCTAssertEqual(afterMerchant[1].resolution, CategorizationResolution(assignment: groceries, source: .businessType))
        XCTAssertEqual(afterMerchant[2].resolution, CategorizationResolution(assignment: dining, source: .merchant))

        // Manual override wins over merchant rule for that single booking only
        TransactionCategorizer.apply(assignment: gifts, scope: .singleBooking, to: afterMerchant[0], in: &profile)
        let afterManual = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(afterManual[0].resolution, CategorizationResolution(assignment: gifts, source: .manual))
        XCTAssertEqual(afterManual[2].resolution, CategorizationResolution(assignment: dining, source: .merchant))

        // Clearing manual override reverts to merchant rule
        TransactionCategorizer.clearOverride(for: afterManual[0], in: &profile)
        let afterClear = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(afterClear[0].resolution, CategorizationResolution(assignment: dining, source: .merchant))
    }

    func testDuplicateBookingsHaveDistinctOccurrenceKeys() {
        let duplicate = DKBBooking(date: "2026-10-05", details: "Kartenzahlung\nAMZN MKTP DE*123", cents: -1999)
        let bookings = [duplicate, duplicate]

        var profile = CategorizationProfile()
        let items = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertNotEqual(items[0].key, items[1].key)

        TransactionCategorizer.apply(assignment: gifts, scope: .singleBooking, to: items[0], in: &profile)
        let updated = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(updated[0].resolution, CategorizationResolution(assignment: gifts, source: .manual))
        XCTAssertNil(updated[1].resolution)
    }

    func testDefaultScopePrefersSingleBookingForMixedMerchants() {
        XCTAssertEqual(
            TransactionCategorizer.defaultScope(merchant: "Amazon", businessType: "Onlinehandel"),
            .singleBooking
        )
        XCTAssertEqual(
            TransactionCategorizer.defaultScope(merchant: "Bargeldabhebung am Geldautomaten", businessType: "Bargeld"),
            .singleBooking
        )
        XCTAssertEqual(
            TransactionCategorizer.defaultScope(merchant: "REWE", businessType: "Supermarkt"),
            .merchant
        )
        XCTAssertEqual(
            TransactionCategorizer.defaultScope(merchant: nil, businessType: nil),
            .singleBooking
        )
    }

    func testOtherMatchingCountRespectsOverridesAndMoreSpecificRules() {
        let bookings = [
            DKBBooking(date: "2026-10-01", details: "Kartenzahlung\nREWE.1/DE", cents: -1000),
            DKBBooking(date: "2026-10-02", details: "Kartenzahlung\nREWE.2/DE", cents: -2000),
            DKBBooking(date: "2026-10-03", details: "Kartenzahlung\nEDEKA.1/DE", cents: -3000),
            DKBBooking(date: "2026-10-04", details: "Kartenzahlung\nLIDL.1/DE", cents: -4000),
        ]

        var profile = CategorizationProfile()
        let initial = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)

        // 1 other REWE, 3 other supermarkets
        XCTAssertEqual(
            TransactionCategorizer.otherMatchingCount(for: initial[0], scope: .merchant, in: initial, profile: profile),
            1
        )
        XCTAssertEqual(
            TransactionCategorizer.otherMatchingCount(for: initial[0], scope: .businessType, in: initial, profile: profile),
            3
        )

        // Manual override on EDEKA and merchant rule on Lidl reduce businessType impact count to 1 (the other REWE)
        TransactionCategorizer.apply(assignment: gifts, scope: .singleBooking, to: initial[2], in: &profile)
        TransactionCategorizer.apply(assignment: dining, scope: .merchant, to: initial[3], in: &profile)
        let updated = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(
            TransactionCategorizer.otherMatchingCount(for: updated[0], scope: .businessType, in: updated, profile: profile),
            1
        )
    }

    func testDisplayNameUsesLiveCategoryNameAndFallsBackWhenMissing() {
        let live = [CategoryResponse(id: 1, name: "Einkauf & Lebensmittel", type: .expense, rank: 1)]
        XCTAssertEqual(groceries.displayName(using: live), "Einkauf & Lebensmittel")
        XCTAssertEqual(dining.displayName(using: live), "Essen gehen")
        XCTAssertEqual(CategoryAssignment.ignored.displayName(using: live), "Ignoriert")
    }

    func testProfilePersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file = tempDir.appending(path: "profile.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        var profile = CategorizationProfile()
        let item = TransactionCategorizer.evaluate(
            bookings: [DKBBooking(date: "2026-10-01", details: "Kartenzahlung\nBAECKEREI.BUESCH/DE", cents: -650)],
            profile: profile
        )[0]
        TransactionCategorizer.apply(assignment: groceries, scope: .businessType, to: item, in: &profile)
        try profile.save(file)

        let reloaded = try CategorizationProfile.load(file)
        XCTAssertEqual(reloaded, profile)
        XCTAssertEqual(reloaded.ruleCount, 1)
    }

    func testBudgetItemAssignmentAndDeduplication() throws {
        let olderVersion = BudgetItemResponse(
            id: 10,
            name: "Weggehen (alt)",
            amount: 150,
            type: .expense,
            frequency: .monthly,
            monthlyAmount: 150,
            planned: true,
            startDate: "2025-01-01",
            endDate: "2025-12-31",
            rootBudgetItemId: 10,
            categoryId: 2
        )
        let currentVersion = BudgetItemResponse(
            id: 25,
            name: "Weggehen",
            amount: 200,
            type: .expense,
            frequency: .monthly,
            monthlyAmount: 200,
            planned: true,
            startDate: "2026-01-01",
            endDate: nil,
            rootBudgetItemId: 10,
            categoryId: 2
        )
        let correction = BudgetItemResponse(
            id: 99,
            name: "Korrektur",
            amount: 20,
            type: .expense,
            frequency: .oneTime,
            monthlyAmount: 20,
            planned: false,
            categoryCorrection: true,
            startDate: "2026-10-01",
            categoryId: 2
        )

        let deduplicated = TransactionCategorizer.deduplicatedSharedBudgetItems(
            from: [olderVersion, currentVersion, correction]
        )
        XCTAssertEqual(deduplicated.count, 1)
        XCTAssertEqual(deduplicated[0].id, 25)
        XCTAssertEqual(deduplicated[0].stableCategorizationId, 10)

        let categories = [CategoryResponse(id: 2, name: "Freizeit", type: .expense, rank: 2)]
        let assignment = CategoryAssignment.budgetItem(
            id: 10,
            name: "Weggehen (alt)",
            categoryId: 2,
            categoryName: "Alt"
        )
        XCTAssertEqual(assignment.displayName(using: categories, budgetItems: deduplicated), "Weggehen")
        XCTAssertEqual(assignment.parentCategoryName(using: categories, budgetItems: deduplicated), "Freizeit")

        var profile = CategorizationProfile()
        let booking = DKBBooking(date: "2026-10-10", details: "Kartenzahlung\n60.SECONDS.TO.NAPOLI/DE", cents: -4800)
        let item = TransactionCategorizer.evaluate(bookings: [booking], profile: profile)[0]
        TransactionCategorizer.apply(assignment: assignment, scope: .businessType, to: item, in: &profile)

        let evaluated = TransactionCategorizer.evaluate(bookings: [booking], profile: profile)
        XCTAssertEqual(evaluated[0].resolution, CategorizationResolution(assignment: assignment, source: .businessType))
    }

    func testBulkApplyAndClearOverridesForMultipleTransactions() {
        let bookings = [
            DKBBooking(date: "2026-10-01", details: "Kartenzahlung\nAMZN MKTP DE*1", cents: -1500),
            DKBBooking(date: "2026-10-02", details: "Kartenzahlung\nAMZN MKTP DE*2", cents: -2500),
            DKBBooking(date: "2026-10-03", details: "Kartenzahlung\nREWE.123/DE", cents: -3000),
        ]

        var profile = CategorizationProfile()
        let initial = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)

        let weggehen = CategoryAssignment.budgetItem(id: 10, name: "Weggehen", categoryId: 2, categoryName: "Freizeit")
        TransactionCategorizer.apply(assignment: weggehen, to: [initial[0], initial[1]], in: &profile)

        let afterBulk = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(afterBulk[0].resolution, CategorizationResolution(assignment: weggehen, source: .manual))
        XCTAssertEqual(afterBulk[1].resolution, CategorizationResolution(assignment: weggehen, source: .manual))
        XCTAssertNil(afterBulk[2].resolution)
        XCTAssertEqual(profile.ruleCount, 0)

        TransactionCategorizer.clearOverrides(for: [afterBulk[0], afterBulk[1]], in: &profile)
        let afterClear = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertNil(afterClear[0].resolution)
        XCTAssertNil(afterClear[1].resolution)
    }

    func testSuggestionsMatchDirectBudgetItemsBusinessTypesAndHistory() {
        let categories = [
            CategoryResponse(id: 1, name: "Lebenshaltung", type: .expense, rank: 1),
            CategoryResponse(id: 2, name: "Freizeit", type: .expense, rank: 2),
            CategoryResponse(id: 3, name: "Versicherungen", type: .expense, rank: 3),
        ]
        let budgetItems = [
            BudgetItemResponse(
                id: 10,
                name: "Weggehen",
                amount: 200,
                type: .expense,
                frequency: .monthly,
                monthlyAmount: 200,
                planned: true,
                startDate: "2026-01-01",
                rootBudgetItemId: 10,
                categoryId: 2
            ),
            BudgetItemResponse(
                id: 11,
                name: "Lebensmittel",
                amount: 600,
                type: .expense,
                frequency: .monthly,
                monthlyAmount: 600,
                planned: true,
                startDate: "2026-01-01",
                rootBudgetItemId: 11,
                categoryId: 1
            ),
            BudgetItemResponse(
                id: 12,
                name: "WGV Rechtsschutz",
                amount: 100,
                type: .expense,
                frequency: .yearly,
                monthlyAmount: 8.33,
                planned: true,
                startDate: "2026-01-01",
                rootBudgetItemId: 12,
                categoryId: 3
            ),
        ]

        let bookings = [
            DKBBooking(date: "2026-10-01", details: "Kartenzahlung\n60.SECONDS.TO.NAPOLI/DE", cents: -4500),
            DKBBooking(date: "2026-10-02", details: "Basislastschrift\nWuertt. Gemeinde-Versicherung a.G. Rechtsschutz", cents: -10023),
            DKBBooking(date: "2026-10-03", details: "Kartenzahlung\nBAECKEREI.BUESCH/DE", cents: -650),
            DKBBooking(date: "2026-10-04", details: "Kartenzahlung\nREWE.123/DE", cents: -5200),
        ]

        var profile = CategorizationProfile()
        let items = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)

        // Restaurant -> suggests "Weggehen" budget item via business type keywords
        let restaurantSuggestions = TransactionCategorizer.suggestions(
            for: items[0],
            in: items,
            categories: categories,
            sharedBudgetItems: budgetItems
        )
        XCTAssertEqual(
            restaurantSuggestions.first?.assignment,
            .budgetItem(id: 10, name: "Weggehen", categoryId: 2, categoryName: "Freizeit")
        )

        // WGV -> directly matches "WGV Rechtsschutz" budget item
        let wgvSuggestions = TransactionCategorizer.suggestions(
            for: items[1],
            in: items,
            categories: categories,
            sharedBudgetItems: budgetItems
        )
        XCTAssertEqual(
            wgvSuggestions.first?.assignment,
            .budgetItem(id: 12, name: "WGV Rechtsschutz", categoryId: 3, categoryName: "Versicherungen")
        )

        // Bakery -> suggests "Lebensmittel" budget item
        let bakerySuggestions = TransactionCategorizer.suggestions(
            for: items[2],
            in: items,
            categories: categories,
            sharedBudgetItems: budgetItems
        )
        XCTAssertEqual(
            bakerySuggestions.first?.assignment,
            .budgetItem(id: 11, name: "Lebensmittel", categoryId: 1, categoryName: "Lebenshaltung")
        )

        // User history overrides default semantic suggestion when prior assignments exist for that type
        let custom = CategoryAssignment.category(id: 2, name: "Freizeit")
        TransactionCategorizer.apply(assignment: custom, scope: .singleBooking, to: items[3], in: &profile)
        let updated = TransactionCategorizer.evaluate(
            bookings: bookings + [DKBBooking(date: "2026-10-05", details: "Kartenzahlung\nEDEKA.456/DE", cents: -1900)],
            profile: profile
        )
        let learned = TransactionCategorizer.suggestions(
            for: updated[4],
            in: updated,
            categories: categories,
            sharedBudgetItems: budgetItems
        )
        XCTAssertEqual(learned.first?.assignment, custom)
    }
}

extension TransactionCategorizerTests {
    func testBroaderRulePreservesMerchantExceptionAndCountsDraft() {
        let bookings = ["REWE", "EDEKA", "REWE"].map {
            DKBBooking(date: "2025-02-02", details: "Kartenzahlung\n\($0)", cents: -500).identified()
        }
        var profile = CategorizationProfile()
        let initial = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        TransactionCategorizer.apply(assignment: gifts, scope: .merchant, to: initial[0], in: &profile)
        let before = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        TransactionCategorizer.apply(assignment: groceries, scope: .businessType, to: before[0], in: &profile)
        let impact = RuleImpact(items: before, newKeys: [before[1].key], proposed: profile)
        XCTAssertEqual(impact.saved, 1)
        XCTAssertEqual(impact.incoming, 1)
        XCTAssertEqual(impact.replaced, 1)
        let after = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(after.map { $0.resolution?.assignment }, [groceries, groceries, gifts])
    }

    func testSharedCashFlowNetsRefundsAndExcludesReservesAndPersonalSpending() {
        let category = ExpenseCategoryGroupResponse(
            categoryId: 1, categoryName: "Test", rank: 0, total: 130,
            hasOneTimeOrDue: true, oneTimeDelta: 0,
            items: [
                .init(budgetItemId: 1, name: "Reserve", monthlyAmount: 10, frequency: .yearly, isDue: false),
                .init(budgetItemId: 1, name: "Due", monthlyAmount: 120, frequency: .yearly, isDue: true),
            ])
        let groups = [nil, Int64(1)].map {
            ExpensePersonGroupResponse(personId: $0, personName: "Test", total: 130, categories: [category])
        }
        let rows = [-500, 100, -200, -300].map {
            DKBBooking(date: "2025-02-02", details: "Test", cents: Int64($0)).identified()
        }
        var profile = CategorizationProfile()
        let keys = TransactionCategorizer.bookingKeys(for: rows)
        profile.bookingOverrides = [keys[0]: groceries, keys[1]: groceries, keys[3]: .ignored]
        let result = SpendingComparison(
            groups: groups, items: TransactionCategorizer.evaluate(bookings: rows, profile: profile),
            categories: [], budgets: [])
        XCTAssertEqual(result.rows[1]?.planned, 120)
        XCTAssertEqual(result.rows[1]?.actual, 4)
        XCTAssertEqual(result.openDebits, 2)
        XCTAssertEqual(result.unresolved, 1)
    }
}

extension TransactionCategorizerTests {
    func testSuggestionDirectionFiltersHistoryBeforeRanking() {
        let categories = [
            CategoryResponse(id: 1, name: "Lebensmittel", type: .expense, rank: 1),
            CategoryResponse(id: 2, name: "Einkommen", type: .income, rank: 2),
        ]
        let income = CategoryAssignment.category(id: 2, name: "Einkommen")
        let bookings = [-120, 120, -150, 150].map {
            DKBBooking(date: "2026-01-01", details: "Kartenzahlung\nREWE", cents: Int64($0)).identified()
        }
        let keys = TransactionCategorizer.bookingKeys(for: bookings)
        var profile = CategorizationProfile()
        profile.bookingOverrides = [keys[0]: groceries, keys[1]: income]
        let items = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        for (index, expected) in [(2, groceries), (3, income)] {
            let suggestions = TransactionCategorizer.suggestions(
                for: items[index], in: items, categories: categories, sharedBudgetItems: [],
                history: AssignmentHistory(items)
            )
            XCTAssertEqual(suggestions.map(\.assignment), [expected])
        }
    }
}

extension TransactionCategorizerTests {
    func testFeinkostSuggestsGroceries() {
        let bookings = ["EXOTICA.FEINKOST", "Exótica Feinkost", "Muster Feinkost"].map {
            DKBBooking(date: "2026-01-01", details: "Kartenzahlung\n\($0)/DE", cents: -500)
        }
        let items = TransactionCategorizer.evaluate(bookings: bookings, profile: CategorizationProfile())
        XCTAssertEqual(items.first?.detectedMerchant, "Exotica Feinkost")
        for item in items {
            XCTAssertEqual(item.businessType, "Feinkost")
            let suggestions = TransactionCategorizer.suggestions(
                for: item, in: items, categories: [.init(id: 1, name: "Lebensmittel", type: .expense, rank: 1)],
                sharedBudgetItems: []
            )
            XCTAssertEqual(suggestions.first?.assignment, groceries)
        }
    }
}

extension TransactionCategorizerTests {
    func testBurgerRestaurantSuggestsWeggehen() {
        for name in ["SCHLOSS.BURGER", "Schlossburger", "Schloss Burger"] {
            let booking = DKBBooking(date: "2026-01-01", details: "Kartenzahlung\n\(name)/DE", cents: -800)
            let items = TransactionCategorizer.evaluate(bookings: [booking], profile: CategorizationProfile())
            guard let item = items.first else { return XCTFail("Missing booking") }
            XCTAssertEqual(item.detectedMerchant, "Schloss Burger")
            XCTAssertEqual(item.businessType, "Restaurant")
            let suggestions = TransactionCategorizer.suggestions(
                for: item, in: items, categories: [.init(id: 1, name: "Weggehen", type: .expense, rank: 1)],
                sharedBudgetItems: []
            )
            XCTAssertEqual(suggestions.first?.assignment, .category(id: 1, name: "Weggehen"))
        }
        XCTAssertEqual(MerchantDetector.businessType(for: "Muster Burger"), "Restaurant")
        for name in ["Schloss Burg", "Verein für Bürger", "Hamburger Hochbahn"] {
            XCTAssertNotEqual(MerchantDetector.businessType(for: name), "Restaurant")
        }
    }
}

extension TransactionCategorizerTests {
    func testEmploymentAgencyAndFamilyBenefitsHaveSeparateSuggestions() {
        let categories = ["Kindergeld", "Arbeitslosengeld"].enumerated().map {
            CategoryResponse(id: Int64($0.offset + 1), name: $0.element, type: .income, rank: 1)
        }
        for (party, expected) in [("Bundesagentur für Arbeit - Familienkasse", "Kindergeld"), ("Agentur für Arbeit", "Arbeitslosengeld")] {
            let booking = DKBBooking(date: "2026-01-01", details: "Gutschrift\n\(party)", cents: 100)
            let items = TransactionCategorizer.evaluate(bookings: [booking], profile: CategorizationProfile())
            let suggestions = TransactionCategorizer.suggestions(for: items[0], in: items, categories: categories, sharedBudgetItems: [])
            XCTAssertEqual(suggestions.map { $0.assignment.displayName(using: categories) }, [expected])
        }
    }
}

extension TransactionCategorizerTests {
    func testExactAmountRulePrecedenceAndPersistence() throws {
        let rows = [-999, -999, -998, 999, -999, -999].enumerated().map { index, amount in
            DKBBooking(
                date: "2026-01-0\(index + 1)", details: "Kartenzahlung\n" + (index == 4 ? "EDEKA" : "REWE"),
                cents: Int64(amount)
            ).identified()
        }
        var profile = CategorizationProfile()
        let initial = TransactionCategorizer.evaluate(bookings: rows, profile: profile)
        TransactionCategorizer.apply(assignment: groceries, scope: .merchant, to: initial[0], in: &profile)
        TransactionCategorizer.apply(assignment: .ignored, scope: .singleBooking, to: initial[5], in: &profile)
        let before = TransactionCategorizer.evaluate(bookings: rows, profile: profile)
        XCTAssertEqual(TransactionCategorizer.otherMatchingCount(for: before[0], scope: .merchantAmount, in: before, profile: profile), 1)
        TransactionCategorizer.apply(assignment: gifts, scope: .merchantAmount, to: before[0], in: &profile)
        profile = try JSONDecoder().decode(CategorizationProfile.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(profile.ruleCount, 2)
        let impact = RuleImpact(items: before, newKeys: [before[1].key], proposed: profile)
        XCTAssertEqual(impact.saved, 1)
        XCTAssertEqual(impact.incoming, 1)
        let after = TransactionCategorizer.evaluate(bookings: rows, profile: profile)
        XCTAssertEqual(after.map { $0.resolution?.assignment }, [gifts, gifts, groceries, groceries, nil, .ignored])
        XCTAssertEqual(after[0].resolution?.source, .merchantAmount)
        TransactionCategorizer.apply(assignment: dining, scope: .merchant, to: after[2], in: &profile)
        XCTAssertEqual(TransactionCategorizer.evaluate(bookings: rows, profile: profile)[0].resolution?.assignment, gifts)
        profile.amountRules = nil
        XCTAssertEqual(TransactionCategorizer.evaluate(bookings: rows, profile: profile)[0].resolution?.assignment, dining)
    }

    func testOldFeinkostRuleStillMatches() {
        var profile = CategorizationProfile()
        profile.merchantRules["exótica feinkost"] = groceries
        profile.migrateMerchantNames()
        let row = DKBBooking(date: "2026-01-01", details: "Kartenzahlung\nEXOTICA.FEINKOST", cents: -100)
        let item = TransactionCategorizer.evaluate(bookings: [row], profile: profile).first
        XCTAssertEqual(item?.displayMerchant, "Exotica Feinkost")
        XCTAssertEqual(item?.resolution?.assignment, groceries)
    }
}

extension TransactionCategorizerTests {
    func testTravelInsuranceDescriptorAndInsurerAliases() {
        for name in ["Muenchener VEREIN Kra", "MÜNCHENER VEREIN", "MuenchenerVerein"] {
            let row = DKBBooking(date: "2025-01-03", details: "Basislastschrift\n\(name) ReisekrankenVers. / TEST", cents: -1234)
            let items = TransactionCategorizer.evaluate(bookings: [row], profile: CategorizationProfile())
            XCTAssertEqual(items.first?.displayMerchant, "Münchener Verein")
            XCTAssertEqual(items.first?.businessType, "Versicherung")
            let suggestions = TransactionCategorizer.suggestions(
                for: items[0], in: items,
                categories: [
                    .init(id: 1, name: "Versicherungen", type: .expense, rank: 1),
                    .init(id: 2, name: "Reisekrankenversicherung", type: .expense, rank: 2),
                ], sharedBudgetItems: [])
            XCTAssertEqual(suggestions.first?.assignment, .category(id: 2, name: "Reisekrankenversicherung"))
        }
        let unknown = DKBBooking(date: "2025-01-03", details: "Basislastschrift\nMuster ReisekrankenVers.", cents: -1500)
        XCTAssertEqual(MerchantDetector.businessType(for: unknown, merchantName: nil), "Versicherung")
        let reference = DKBBooking(date: "2025-01-03", details: "Basislastschrift\nMuster Vers.Nr. TEST", cents: -1500)
        XCTAssertNil(MerchantDetector.businessType(for: reference, merchantName: nil))
    }
}

extension TransactionCategorizerTests {
    func testAccountRulesWorkWithoutMerchantAndRespectOverrides() throws {
        let rows = ["DE09000000000000000001", "DE09000000000000000001", "DE79000000000000000002", nil].enumerated().map {
            DKBBooking(
                date: "2025-02-01", details: "Test \($0.offset)", cents: -100, counterpartyIBAN: $0.element,
                creditorID: "DE00ZZZ00000000001")
        }
        var profile = CategorizationProfile()
        let items = TransactionCategorizer.evaluate(bookings: rows, profile: profile)
        TransactionCategorizer.apply(assignment: gifts, scope: .creditor, to: items[2], in: &profile)
        TransactionCategorizer.apply(assignment: groceries, scope: .account, to: items[0], in: &profile)
        XCTAssertEqual(TransactionCategorizer.otherMatchingCount(for: items[0], scope: .account, in: items, profile: profile), 1)
        TransactionCategorizer.apply(assignment: .ignored, scope: .singleBooking, to: items[1], in: &profile)
        let saved = try JSONDecoder().decode(CategorizationProfile.self, from: JSONEncoder().encode(profile))
        let after = TransactionCategorizer.evaluate(bookings: rows, profile: saved)
        XCTAssertEqual(after.map { $0.resolution?.assignment }, [groceries, .ignored, gifts, gifts])
        XCTAssertEqual(saved.ruleCount, 2)
    }
}

extension TransactionCategorizerTests {
    func testRulePreviewMatchesSavedDebitsAndExcludesRefunds() throws {
        let rows = [-250, -250, 250].map {
            DKBBooking(date: "2026-01-03", details: "REWE", cents: Int64($0)).identified()
        }
        let categories = [CategoryResponse(id: 1, name: "Food", type: .expense, rank: 1)]
        var profile = CategorizationProfile()
        let before = TransactionCategorizer.evaluate(bookings: rows, profile: profile, categories: categories)
        XCTAssertEqual(TransactionCategorizer.otherMatchingCount(for: before[0], scope: .merchant, in: before, profile: profile), 1)
        let target = CategoryAssignment.category(id: 1, name: "Food")
        TransactionCategorizer.apply(assignment: target, scope: .merchant, to: before[0], in: &profile)
        let impact = RuleImpact(items: before, newKeys: [before[1].key], proposed: profile, categories: categories)
        XCTAssertEqual(impact.saved, 1)
        XCTAssertEqual(impact.incoming, 1)
        let after = TransactionCategorizer.evaluate(bookings: rows, profile: profile, categories: categories)
        XCTAssertEqual(after.map { $0.resolution?.assignment }, [target, target, nil])
    }

    func testBulkSelectionSurvivesReopeningIdenticalRows() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger")
        let rows = (0..<3).map { _ in DKBBooking(date: "2026-01-03", details: "Example", cents: -250).identified() }
        var profile = CategorizationProfile()
        let before = TransactionCategorizer.evaluate(bookings: rows, profile: profile)
        let selected = [before[0], before[2]]
        let target = CategoryAssignment.category(id: 1, name: "Food")
        TransactionCategorizer.apply(assignment: target, to: selected, in: &profile)
        _ = try DKBLedger.commit(nil, draft: .init(iban: "test", bookings: rows), profile: profile, file: file)
        let saved = try XCTUnwrap(DKBLedger.load(file))
        let after = TransactionCategorizer.evaluate(bookings: saved.bookings, profile: try XCTUnwrap(saved.profile))
        XCTAssertEqual(Set(after.filter { $0.resolution?.assignment == target }.map(\.key)), Set(selected.map(\.key)))
    }
}

extension TransactionCategorizerTests {
    func testLearningRequiresConfirmationAndResets() throws {
        let first = DKBBooking(date: "2025-01-01", details: "Nordsternhandel 123\nBestellung", cents: -100)
        let next = DKBBooking(date: "2025-01-02", details: "Nordsternhandel 456\nBestellung", cents: -200)
        let edit = MerchantCorrection(name: "Nordstern", type: "Testbranche")
        var profile = CategorizationProfile()
        profile.merchantRules["nordstern"] = groceries
        profile.corrections = [TransactionCategorizer.correctionKey(first): edit]
        let restored = try JSONDecoder().decode(CategorizationProfile.self, from: JSONEncoder().encode(profile))
        let rows = TransactionCategorizer.evaluate(bookings: [first, next], profile: restored)
        XCTAssertEqual(rows[0].displayMerchant, edit.name)
        XCTAssertEqual(rows[0].resolution?.assignment, groceries)
        XCTAssertEqual(rows[1].recognitionSuggestion, edit)
        XCTAssertNil(rows[1].resolution)
        profile.corrections = nil
        XCTAssertNil(TransactionCategorizer.evaluate(bookings: [next], profile: profile)[0].recognitionSuggestion)
    }

    func testLocalCardNamesRespectLocationAndSuggestBudgets() {
        let categories = [
            CategoryResponse(id: 1, name: "Lebensmittel", type: .expense, rank: 1),
            CategoryResponse(id: 2, name: "Weggehen", type: .expense, rank: 2),
        ]
        for (text, name, type, budget) in [
            ("Bürgerhaus/Ratingen", "Bürgerhaus Ratingen", "Restaurant", "Weggehen"),
            ("Buergerhaus Ratingen/Ratingen", "Bürgerhaus Ratingen", "Restaurant", "Weggehen"),
            ("Benninghofen/Ratingen", "Bauerngarten Benninghoven", "Hofladen", "Lebensmittel"),
            ("BENNINGHOVEN/Ratingen", "Bauerngarten Benninghoven", "Hofladen", "Lebensmittel"),
            ("Dola Pinet/Düsseldorf", "Dola Pinet", "Restaurant", "Weggehen"),
        ] {
            let booking = DKBBooking(date: "2025-01-01", details: "Kartenzahlung\n" + text, cents: -100)
            let items = TransactionCategorizer.evaluate(bookings: [booking], profile: CategorizationProfile())
            let item = items[0]
            XCTAssertEqual(item.detectedMerchant, name)
            XCTAssertEqual(item.businessType, type)
            XCTAssertNil(item.resolution)
            if name == "Dola Pinet" { XCTAssertEqual(item.recognitionSuggestion?.name, "La Pineta") }
            let suggestions = TransactionCategorizer.suggestions(
                for: item, in: items, categories: categories, sharedBudgetItems: []
            )
            XCTAssertEqual(suggestions.first?.assignment.displayName(using: categories), budget)
        }
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nBenninghoven/Ratingen"))
        XCTAssertNil(MerchantDetector.name(in: "Kartenzahlung\nBürgerhaus/Berlin"))
        XCTAssertEqual(MerchantDetector.businessType(for: "Hofladen Beispiel"), "Hofladen")
    }

    func testChildRelatedMerchantsSuggestChildrenWithoutAssigning() {
        for (text, name, type) in [
            ("SP.QOOKIE.BABY", "Qookie", "Babybedarf"),
            ("Geuther - PayPal", "Geuther", "Babybedarf"),
            ("Baby Kochs", "Baby Kochs", "Babybedarf"),
            ("Zettle..Lolle...Bolle", "Lolle & Bolle", "Kinderbedarf"),
            ("Lolle und Bolle", "Lolle & Bolle", "Kinderbedarf"),
            ("Mollie * Klebekerlchen", "Klebekerlchen", "Kinderbedarf"),
            ("Kinder.Klassiker", "Kinder-Klassiker", "Spielwaren"),
        ] {
            let booking = DKBBooking(date: "2025-01-01", details: text, cents: -100)
            let items = TransactionCategorizer.evaluate(bookings: [booking], profile: CategorizationProfile())
            let item = items[0]
            XCTAssertEqual(item.detectedMerchant, name, text)
            XCTAssertEqual(item.businessType, type, text)
            XCTAssertNil(item.resolution)
            let suggestions = TransactionCategorizer.suggestions(
                for: item, in: items, categories: [.init(id: 1, name: "Kinder", type: .expense, rank: 1)],
                sharedBudgetItems: []
            )
            XCTAssertEqual(suggestions.first?.assignment, .category(id: 1, name: "Kinder"), text)
        }
        XCTAssertNil(MerchantDetector.name(in: "Überweisung\nAlex Geuther"))
        XCTAssertNil(MerchantDetector.name(in: "Kinderleicht"))
        XCTAssertEqual(MerchantDetector.name(in: "Rock.und.Rolli"), "Rock und Rolli")
        XCTAssertEqual(MerchantDetector.businessType(for: "Rock und Rolli"), "Secondhand")
    }

    func testProviderHintsRequireConfirmation() {
        var profile = CategorizationProfile()
        profile.merchantRules["tripper"] = groceries
        let examples = [
            "Tripper BV - PayPal", "PAYPAL *TRIPPER BV 123",
            "PayPal Europe\nReferenz 123\nIhr Einkauf bei\nTripper BV",
        ]
        for details in examples {
            let booking = DKBBooking(date: "2025-01-01", details: details, cents: -100)
            let item = TransactionCategorizer.evaluate(bookings: [booking], profile: profile)[0]
            XCTAssertEqual(item.recognitionSuggestion, MerchantCorrection(name: "Tripper", type: "Freizeit"))
            XCTAssertNil(item.displayMerchant)
            XCTAssertNil(item.resolution)
        }
    }

    func testTerminalLabelsAndEmptyProviderReferences() {
        let hint = MerchantDetector.providerSuggestion("SUMUP..MUSTER.KOCHSHOP/TEST\nVISA Debitkartenumsatz vom 12.02.2025")
        XCTAssertEqual(hint?.name, "MUSTER KOCHSHOP")
        XCTAssertEqual(hint?.type, "Einzelhandel")
        for text in [
            "PayPal Europe\nIhr Einkauf bei", "PayPal Europe\nIhr Einkauf bei Max Muster",
            "Ihr Einkauf - PayPal", "Überweisung\nMax Muster\nIhr Einkauf bei Tripper",
            "PAYPAL *123456", "Kartenzahlung\nSumUp *123456",
        ] {
            XCTAssertNil(MerchantDetector.providerSuggestion(text), text)
        }
    }

    func testTypeRequiresIndependentAgreement() {
        var profile = CategorizationProfile()
        profile.corrections = [
            "a": MerchantCorrection(name: "Wolkenladen Nord", type: "Testbranche"),
            "b": MerchantCorrection(name: "Wolkenladen Süd", type: "Testbranche"),
        ]
        let booking = DKBBooking(date: "2025-01-01", details: "Wolkenladen Beispielhausen", cents: -100)
        func hint() -> String? {
            TransactionCategorizer.evaluate(bookings: [booking], profile: profile)[0].recognitionSuggestion?.type
        }
        XCTAssertEqual(hint(), "Testbranche")
        profile.corrections?["c"] = MerchantCorrection(name: "Wolkenladen West", type: "Andere")
        XCTAssertNil(hint())
    }

    func testIdentityIndexRejectsAmbiguousAndUnknownNames() {
        let index = MerchantIndex([("Musterhandel", "A"), ("Musterhandel", "B"), ("Wolkenhaus", "C")])
        XCTAssertNil(index.match("Musterhandel"))
        XCTAssertNil(index.match("XYZ"))
        XCTAssertNil(index.match("Woxyzqrstu"))
        XCTAssertEqual(index.match("Wolken.Haus 42"), "C")
        XCTAssertEqual(MerchantDetector.identityIndex.match("Rossmann"), "Rossmann")
    }
}

#if DEBUG
extension TransactionCategorizerTests {
    func testReviewAcrossMonthsAndBatchConfirmation() throws {
        let bookings = ["REWE.123", "REWE.456", "REWE.123", "ALDI.42", "Unbekanntxyz"].enumerated().map {
            DKBBooking(date: "2025-0\($0.offset + 1)-01", details: "Kartenzahlung\n\($0.element)/TEST", cents: -100)
        }
        var profile = CategorizationProfile()
        func review() -> MerchantReviewQueue {
            MerchantReviewQueue(TransactionCategorizer.evaluate(bookings: bookings, profile: profile), profile: profile)
        }
        let queue = review()
        let rewe = try XCTUnwrap(queue.groups.first { $0.name == "REWE" })
        XCTAssertEqual(rewe.rows.count, 3)
        XCTAssertEqual(rewe.keys.count, 2)
        XCTAssertEqual(queue.groups.first?.id, rewe.id)
        XCTAssertEqual(queue.batch([rewe.id]).count, 2)
        profile.corrections = queue.batch(Set(queue.groups.map(\.id)))
        XCTAssertEqual(profile.corrections?.count, 3)
        XCTAssertEqual(review().confirmedNames, 4)
        XCTAssertEqual(review().confirmedTypes, 4)
        XCTAssertEqual(review().groups.count, 1)
        XCTAssertTrue(review().batch([rewe.id]).isEmpty)
    }

    func testReviewKeepsProcessorRowsSeparateAndPreservesCorrections() {
        let bookings = (1...3).map { day in
            DKBBooking(date: "2025-01-0\(day)", details: "PayPal *Musterladen", cents: -100, ledgerID: UUID())
        }
        var profile = CategorizationProfile()
        profile.corrections = [TransactionCategorizer.correctionKey(bookings[0]): MerchantCorrection(name: "Muster", type: nil)]
        let queue = MerchantReviewQueue(TransactionCategorizer.evaluate(bookings: bookings, profile: profile), profile: profile)
        XCTAssertEqual(queue.groups.count, 3)
        XCTAssertEqual(queue.confirmedNames, 1)
        XCTAssertEqual(queue.confirmedTypes, 0)
        XCTAssertTrue(queue.groups.allSatisfy { $0.rows.count == 1 })
    }
}
#endif

#if DEBUG
extension TransactionCategorizerTests {
    func testTrainingSnapshotPreservesOriginalPredictionAndExcludesBookingData() throws {
        let booking = DKBBooking(date: "2025-02-01", details: "Kartenzahlung\nREWE.4711/TESTORT\nGeheimtext", cents: -123456)
        var profile = CategorizationProfile()
        let key = TransactionCategorizer.correctionKey(booking)
        let rows = TransactionCategorizer.evaluate(bookings: [booking], profile: profile)
        profile.record([key: MerchantCorrection(name: "REWE", type: "Supermarkt")], items: rows)
        XCTAssertEqual(profile.examples.first?.merchantDecision, "accepted")
        let updated = TransactionCategorizer.evaluate(bookings: [booking], profile: profile)
        profile.record([key: MerchantCorrection(name: "Testmarkt", type: "Einzelhandel")], items: updated)
        var restored = try JSONDecoder().decode(CategorizationProfile.self, from: JSONEncoder().encode(profile))
        let example = try XCTUnwrap(restored.examples.first)
        XCTAssertEqual(example.predictedMerchant, "REWE")
        XCTAssertEqual(example.merchantDecision, "corrected")
        XCTAssertEqual(example.typeDecision, "corrected")
        XCTAssertNil(example.merchantSimilarity)
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(restored.examples), encoding: .utf8))
        for excluded in ["4711", "TESTORT", "Geheimtext", "123456", "2025-02-01", key] {
            XCTAssertFalse(json.contains(excluded))
        }
        XCTAssertTrue(ClassificationRuleSync.localRules(from: restored).isEmpty)
        restored.corrections?.removeValue(forKey: key)
        XCTAssertTrue(restored.examples.isEmpty)
    }

    func testTrainingScrubsContactAndBankIdentifiers() {
        XCTAssertNil(MerchantExample.scrub("test@example.invalid"))
        XCTAssertNil(MerchantExample.scrub("DE00 0000 0000 0000 0000 00"))
        XCTAssertNil(MerchantExample.scrub("123456789"))
        XCTAssertEqual(MerchantExample.scrub("Testladen.123"), "Testladen")
        XCTAssertEqual(MerchantExample.decision(nil, "Test"), "provided")
        XCTAssertEqual(MerchantExample.decision("Test", nil), "unconfirmed")
    }
}
#endif

#if DEBUG
extension TransactionCategorizerTests {
    func testTrainingPrefillsCounterpartyWithoutBatchConfirmingRawText() throws {
        let booking = DKBBooking(date: "2025-01-01", details: "Wolkenkontor/TEST\nPrivate Notiz", cents: -100)
        let items = TransactionCategorizer.evaluate(bookings: [booking], profile: CategorizationProfile())
        let group = try XCTUnwrap(MerchantReviewQueue(items, profile: CategorizationProfile()).groups.first)
        XCTAssertEqual(group.prefilledName, "Wolkenkontor")
        XCTAssertFalse(group.ready)
        let known = DKBBooking(date: "2025-01-02", details: "Kartenzahlung\nREWE.123/TEST", cents: -100)
        let rows = TransactionCategorizer.evaluate(bookings: [known], profile: CategorizationProfile())
        XCTAssertEqual(MerchantReviewQueue(rows, profile: CategorizationProfile()).groups.first?.prefilledName, "REWE")
    }
}
#endif

extension TransactionCategorizerTests {
    func testBusinessTypeRefundsNetAgainstPurchasesAndRespectOverrides() {
        let categories = [
            CategoryResponse(id: 1, name: "Lebensmittel", type: .expense, rank: 1),
            CategoryResponse(id: 2, name: "Einkommen", type: .income, rank: 2),
        ]
        let rows = [("Picnic", 300), ("REWE", 100), ("Picnic", -1000), ("Shell", 400), ("ALDI", 200)]
            .map { DKBBooking(date: "2025-01-03", details: $0.0, cents: Int64($0.1)).identified() }
        var profile = CategorizationProfile()
        profile.bookingOverrides[TransactionCategorizer.bookingKeys(for: rows)[4]] = .ignored
        let before = TransactionCategorizer.evaluate(bookings: rows, profile: profile, categories: categories)
        TransactionCategorizer.apply(assignment: groceries, scope: .businessType, to: before[0], in: &profile)
        let impact = RuleImpact(items: before, newKeys: [before[1].key], proposed: profile, categories: categories)
        XCTAssertEqual(impact.saved, 2)
        XCTAssertEqual(impact.incoming, 1)
        let after = TransactionCategorizer.evaluate(bookings: rows, profile: profile, categories: categories)
        XCTAssertEqual(after.map { $0.resolution?.assignment }, [groceries, groceries, groceries, nil, .ignored])
        let comparison = SpendingComparison(groups: [], items: after, categories: categories, budgets: [])
        XCTAssertEqual(comparison.rows[1]?.actual, 6)
        let income = CategoryAssignment.category(id: 2, name: "Einkommen")
        TransactionCategorizer.apply(assignment: income, scope: .businessType, to: before[0], in: &profile)
        let credits = TransactionCategorizer.evaluate(bookings: rows, profile: profile, categories: categories)
        XCTAssertEqual(credits.map { $0.resolution?.assignment }, [income, income, nil, nil, .ignored])
    }
}

extension TransactionCategorizerTests {
    func testLocalPartyRuleUsesStatementNameAndDirection() throws {
        let bookings = [
            DKBBooking(date: "2025-01-01", details: "Gutschrift\nMira Muster\nTest A", cents: 100),
            DKBBooking(date: "2025-02-01", details: "MIRA   MUSTER · Test B", cents: 999),
            DKBBooking(date: "2025-02-01", details: "Überweisung\nMira Muster", cents: -100),
            DKBBooking(date: "2025-02-01", details: "Andere Firma · Mira Muster", cents: 100),
        ]
        var profile = CategorizationProfile()
        let rows = TransactionCategorizer.evaluate(bookings: bookings, profile: profile)
        XCTAssertEqual(TransactionCategorizer.otherMatchingCount(for: rows[0], scope: .counterparty, in: rows, profile: profile), 1)
        TransactionCategorizer.apply(assignment: gifts, scope: .counterparty, to: rows[0], in: &profile)
        XCTAssertEqual(profile.ruleCount, 1)
        XCTAssertTrue(ClassificationRuleSync.localRules(from: profile).isEmpty)
        let saved = try JSONDecoder().decode(CategorizationProfile.self, from: JSONEncoder().encode(profile))
        let after = TransactionCategorizer.evaluate(bookings: bookings, profile: saved)
        XCTAssertEqual(after.map { $0.resolution?.source }, [.counterparty, .counterparty, nil, nil])
        profile.bookingOverrides[rows[1].key] = .ignored
        XCTAssertEqual(TransactionCategorizer.resolved(rows[1], profile)?.assignment, .ignored)
        profile.restoreEdits(from: CategorizationProfile())
        XCTAssertEqual(profile.ruleCount, 0)
    }

    func testFairsharePersonUsesUniqueAccountOrPossibleFullName() {
        let people = [PersonResponse(id: 1, name: "Mira Muster", username: "test", hasPassword: false)]
        let account = BankAccountResponse(id: 2, name: "Test", ownerId: 1, startDate: nil, endDate: nil, iban: "DE09 000000000000000001")
        var row = DKBBooking(date: "2025-01-01", details: "Gutschrift\nMuster, Mira", cents: 100)
        XCTAssertTrue(row.fairsharePerson(people, accounts: [])?.contains("Möglicherweise") == true)
        XCTAssertNil(row.fairsharePerson(people + people, accounts: []))
        row.counterpartyIBAN = account.normalizedIBAN
        XCTAssertEqual(row.fairsharePerson(people, accounts: [account]), "Fairshare · Mira Muster (IBAN)")
        XCTAssertNil(row.fairsharePerson(people, accounts: [account, account]))
        let shared = BankAccountResponse(id: 3, name: "Gemeinsam", ownerId: nil, startDate: nil, endDate: nil, iban: account.iban)
        XCTAssertNil(row.fairsharePerson(people, accounts: [shared]))
        row.statementParty = ""
        XCTAssertNil(row.partyRuleKey)
        row.statementParty = "Mira"
        row.counterpartyIBAN = nil
        XCTAssertNil(row.fairsharePerson(people, accounts: []))
    }
}

extension TransactionCategorizerTests {
    func testEditingAndRemovingRulesPreservesManualAssignments() {
        var profile = CategorizationProfile()
        let item = CategoryAssignment.budgetItem(id: 12, name: "Test", categoryId: nil, categoryName: nil)
        profile.bookingOverrides = ["manual": item, "other": .ignored]
        profile.amountRules = ["key": MerchantAmountRule(merchant: "Example", cents: -100, assignment: .ignored)]
        profile.setTarget(item, for: .amount("key"))
        XCTAssertEqual(profile.amountRules?["key"]?.cents, -100)
        XCTAssertEqual(profile.amountRules?["key"]?.assignment, item)
        profile.setTarget(nil, for: .amount("key"))
        XCTAssertEqual(profile.bookingOverrides["manual"], item)
        XCTAssertEqual(profile.ruleCount, 0)
        profile.merchantRules["other"] = .ignored
        profile.counterpartyRules = ["in:test": item]
        profile.identifierRules = ["ID:test": item]
        profile.businessTypeRules["test"] = item
        XCTAssertTrue(profile.detachBudgetItem(12))
        XCTAssertEqual(profile.bookingOverrides, ["other": .ignored])
        XCTAssertEqual(profile.ruleCount, 1)
        XCTAssertFalse(profile.detachBudgetItem(12))
    }

    func testRetainedRulesAreScopedAndDryRunDoesNotPersist() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = StatementLibrary(root: root, scope: "test")
        let file = library.rules(library.file(for: "synthetic"))
        var profile = CategorizationProfile()
        profile.merchantRules["test"] = .budgetItem(id: 1, name: "Test", categoryId: nil, categoryName: nil)
        try profile.save(file)
        XCTAssertFalse(try StatementLibrary(root: root, scope: "other").detachBudgetItem(1, commit: true))
        XCTAssertTrue(try library.detachBudgetItem(1, commit: false))
        XCTAssertEqual(try CategorizationProfile.load(file), profile)
        XCTAssertTrue(try library.detachBudgetItem(1, commit: true))
        XCTAssertEqual(try CategorizationProfile.load(file).ruleCount, 0)
    }
}
