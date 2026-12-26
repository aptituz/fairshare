// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class MonthlySummaryDecodingTests: XCTestCase {
    func testDecodesBackendMonthlySummaryResponse() throws {
        let json = """
            {
              "totalHouseholdIncome": 6200.00,
              "totalHouseholdExpenditure": 3400.50,
              "householdBudgetBalance": 2799.50,
              "incomeGroups": [
                {
                  "personId": 1,
                  "personName": "Alex",
                  "total": 3500.00,
                  "items": [
                    {
                      "budgetItemId": 100,
                      "name": "Gehalt Alex",
                      "monthlyAmount": 3500.00,
                      "frequency": "MONTHLY"
                    }
                  ]
                }
              ],
              "expenseGroups": [
                {
                  "personName": "Gemeinsam",
                  "total": 1500.00,
                  "categories": [
                    {
                      "categoryId": 10,
                      "categoryName": "Wohnen",
                      "rank": 1,
                      "total": 1500.00,
                      "hasOneTimeOrDue": true,
                      "oneTimeDelta": 500.00,
                      "items": [
                        {
                          "budgetItemId": 200,
                          "name": "Versicherung (faellig)",
                          "monthlyAmount": 500.00,
                          "frequency": "YEARLY",
                          "due": true
                        }
                      ]
                    }
                  ]
                }
              ]
            }
            """

        let data = try XCTUnwrap(json.data(using: .utf8))
        let summary = try JSONDecoder().decode(MonthlySummaryResponse.self, from: data)

        XCTAssertEqual(summary.totalHouseholdIncome, Decimal(string: "6200.00"))
        XCTAssertEqual(summary.householdBudgetBalance, Decimal(string: "2799.50"))
        XCTAssertEqual(summary.incomeGroups.first?.personName, "Alex")
        XCTAssertEqual(summary.expenseGroups.first?.categories.first?.items.first?.isDue, true)
    }

    func testDecodesBackendMonthlyCostSplitResponse() throws {
        let json = """
            {
              "totalHouseholdIncome": 6200.00,
              "totalHouseholdIncomeRecurring": 6000.00,
              "totalHouseholdExpenditure": 3400.50,
              "sharedHouseholdExpenditureTotal": 2500.50,
              "sharedHouseholdDueExpensesTotal": 2200.00,
              "personalHouseholdDueExpensesTotal": 900.00,
              "sharedHouseholdReserveShare": 300.50,
              "sharedHouseholdBudgetBalanceWithoutOneTimeIncome": 2599.50,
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
        let split = try JSONDecoder().decode(MonthlyCostSplitResponse.self, from: data)

        XCTAssertEqual(split.budgetPerPerson, Decimal(string: "1299.75"))
        XCTAssertEqual(split.costSplit.count, 2)
        XCTAssertEqual(split.costSplit[0].name, "Alex")
        XCTAssertEqual(split.costSplit[0].personalContribution, Decimal(string: "2200.25"))
    }
}
