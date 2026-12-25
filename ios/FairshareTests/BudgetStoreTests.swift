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

    func testLoadsSummaryAndCategoriesAndShiftsMonths() async {
        let defaults = makeDefaults()
        let api = StubFairshareAPI()
        await api.setCategoriesResult(
            .success([
                CategoryResponse(id: 20, name: "Freizeit", type: .expense, rank: 2),
                CategoryResponse(id: 10, name: "Wohnen", type: .expense, rank: 1),
            ]))
        await api.setMonthlySummaryHandler { month in
            let budgetPerPerson = Decimal(month.month * 100)
            return MonthlySummaryResponse(
                totalHouseholdIncome: 5000,
                totalHouseholdIncomeRecurring: 5000,
                totalHouseholdExpenditure: 3000,
                totalHouseholdDueExpenses: 2800,
                householdBudgetBalance: 2000,
                sharedHouseholdBudgetBalanceWithoutOneTimeIncome: 2000,
                expensesByCategory: [],
                incomeByCategory: [],
                incomeByBudgetItem: [],
                incomeByPerson: [],
                expensesByPerson: [],
                expensesByBudgetItem: [],
                sharedHouseholdIncomeTotal: 0,
                sharedHouseholdExpenditureTotal: 2500,
                sharedHouseholdDueExpensesTotal: 2300,
                personalHouseholdDueExpensesTotal: 500,
                sharedHouseholdReserveShare: 200,
                budgetPerPerson: budgetPerPerson,
                costSplit: []
            )
        }

        defaults.set("2026-06", forKey: "fairshare.selectedMonth")
        let store = BudgetStore(api: api, userDefaults: defaults)

        await store.loadAll()
        XCTAssertEqual(store.selectedMonth, YearMonth(year: 2026, month: 6))
        XCTAssertEqual(store.summary?.budgetPerPerson, 600)
        XCTAssertEqual(store.categories.count, 2)
        XCTAssertEqual(store.categoryRank(id: 10, fallbackName: "Wohnen"), 1)
        XCTAssertEqual(store.categoryRank(id: 20, fallbackName: "Freizeit"), 2)
        XCTAssertEqual(store.categoryRank(id: nil, fallbackName: "Keine"), Int.max)

        await store.shiftMonth(by: 1)
        XCTAssertEqual(store.selectedMonth, YearMonth(year: 2026, month: 7))
        XCTAssertEqual(store.summary?.budgetPerPerson, 700)
        XCTAssertEqual(defaults.string(forKey: "fairshare.selectedMonth"), "2026-07")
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
