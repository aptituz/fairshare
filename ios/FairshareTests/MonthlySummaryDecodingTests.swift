// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class MonthlySummaryDecodingTests: XCTestCase {
    func testDecodesBackendMonthlySummaryResponse() throws {
        let json = """
            {
              "totalHouseholdIncome": 6200.00,
              "totalHouseholdIncomeRecurring": 6000.00,
              "totalHouseholdExpenditure": 3400.50,
              "totalHouseholdDueExpenses": 3100.00,
              "householdBudgetBalance": 2799.50,
              "sharedHouseholdBudgetBalanceWithoutOneTimeIncome": 2599.50,
              "expensesByCategory": [
                { "categoryId": 10, "categoryName": "Wohnen", "monthlyAmount": 1500.00 }
              ],
              "incomeByCategory": [
                { "categoryId": 1, "categoryName": "Gehalt", "monthlyAmount": 6000.00 }
              ],
              "incomeByBudgetItem": [
                {
                  "budgetItemId": 100,
                  "budgetItemName": "Gehalt Alex",
                  "monthlyAmount": 3500.00,
                  "personId": 1,
                  "personName": "Alex",
                  "categoryId": 1,
                  "categoryName": "Gehalt",
                  "frequency": "MONTHLY",
                  "due": true
                }
              ],
              "incomeByPerson": [
                { "personId": 1, "personName": "Alex", "monthlyAmount": 3500.00 }
              ],
              "expensesByPerson": [
                { "personId": 1, "personName": "Alex", "monthlyAmount": 400.00 }
              ],
              "expensesByBudgetItem": [],
              "sharedHouseholdIncomeTotal": 0.00,
              "sharedHouseholdExpenditureTotal": 2500.50,
              "sharedHouseholdDueExpensesTotal": 2200.00,
              "personalHouseholdDueExpensesTotal": 900.00,
              "sharedHouseholdReserveShare": 300.50,
              "budgetPerPerson": 1299.75,
              "costSplit": [
                {
                  "personId": 1,
                  "name": "Alex",
                  "personalIncome": 3500.00,
                  "personalExpenses": 400.00,
                  "personalReserveShare": 50.00,
                  "personalUsableIncome": 3100.00,
                  "personalCostShare": 2200.25,
                  "personalContribution": 2200.25
                },
                {
                  "personId": 2,
                  "name": "Sam",
                  "personalIncome": 2500.00,
                  "personalExpenses": 500.00,
                  "personalReserveShare": 75.00,
                  "personalUsableIncome": 2000.00,
                  "personalCostShare": 1200.25,
                  "personalContribution": 1200.25
                }
              ]
            }
            """

        let data = try XCTUnwrap(json.data(using: .utf8))
        let summary = try JSONDecoder().decode(MonthlySummaryResponse.self, from: data)

        XCTAssertEqual(summary.totalHouseholdIncome, Decimal(string: "6200.00"))
        XCTAssertEqual(summary.budgetPerPerson, Decimal(string: "1299.75"))
        XCTAssertEqual(summary.costSplit.count, 2)
        XCTAssertEqual(summary.costSplit[0].name, "Alex")
        XCTAssertEqual(summary.costSplit[0].personalContribution, Decimal(string: "2200.25"))
        XCTAssertEqual(summary.incomeByBudgetItem.first?.isDue, true)
    }
}
