// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

@MainActor
final class BudgetStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suiteName = "com.fairshare.tests.budgetstore.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }

    func testLoadsSummaryAndCategoriesAndShiftsMonthsWithoutRefetchingReferenceData() async {
        let defaults = makeDefaults()
        let api = StubFairshareAPI()
        await api.setCategoriesResult(
            .success([
                CategoryResponse(id: 20, name: "Freizeit", type: .expense, rank: 2),
                CategoryResponse(id: 10, name: "Wohnen", type: .expense, rank: 1),
            ]))
        await api.setMonthlySummaryHandler { month in
            let balance = Decimal(month.month * 100)
            return MonthlySummaryResponse(
                totalHouseholdIncome: 5000,
                totalHouseholdExpenditure: 5000 - balance,
                householdBudgetBalance: balance,
                incomeGroups: [],
                expenseGroups: []
            )
        }

        defaults.set("2026-06", forKey: "fairshare.selectedMonth")
        let store = BudgetStore(api: api, userDefaults: defaults)

        await store.loadAll()
        XCTAssertEqual(store.selectedMonth, YearMonth(year: 2026, month: 6))
        XCTAssertEqual(store.summary?.householdBudgetBalance, 600)
        XCTAssertEqual(store.categories.count, 2)
        XCTAssertEqual(store.categoryRank(id: 10, fallbackName: "Wohnen"), 1)
        XCTAssertEqual(store.categoryRank(id: 20, fallbackName: "Freizeit"), 2)
        XCTAssertEqual(store.categoryRank(id: nil, fallbackName: "Keine"), Int.max)

        await store.shiftMonth(by: 1)
        XCTAssertEqual(store.selectedMonth, YearMonth(year: 2026, month: 7))
        XCTAssertEqual(store.summary?.householdBudgetBalance, 700)
        XCTAssertEqual(defaults.string(forKey: "fairshare.selectedMonth"), "2026-07")

        let categoriesFetches = await api.categoriesFetchCount
        let personsFetches = await api.personsFetchCount
        let accountsFetches = await api.savingsAccountsFetchCount
        XCTAssertEqual(categoriesFetches, 1)
        XCTAssertEqual(personsFetches, 1)
        XCTAssertEqual(accountsFetches, 1)
    }

    func testTriggersUnauthorizedCallbackOn401() async {
        let defaults = makeDefaults()
        let api = StubFairshareAPI()
        await api.setMonthlySummaryHandler { _ in
            throw APIError.httpError(
                statusCode: 401,
                message: nil,
                method: "GET",
                path: "/api/budget/monthly-summary",
                requestId: nil
            )
        }

        var unauthorizedCalled = false
        let store = BudgetStore(
            api: api,
            userDefaults: defaults,
            onUnauthorized: {
                unauthorizedCalled = true
            }
        )

        await store.loadAll()

        XCTAssertTrue(unauthorizedCalled)
        XCTAssertNil(store.summary)
        XCTAssertTrue(store.categories.isEmpty)
    }
}
