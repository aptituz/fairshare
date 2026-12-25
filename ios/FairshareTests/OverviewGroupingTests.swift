// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class OverviewGroupingTests: XCTestCase {
    func testIncomeGroupsPutGemeinsamFirstAndFlagOneTimeItems() {
        let summary = makeSummary(
            incomeItems: [
                BudgetItemSummary(
                    budgetItemId: 2,
                    budgetItemName: "Gehalt",
                    monthlyAmount: 3000,
                    personId: 1,
                    personName: "Sam",
                    categoryId: 1,
                    categoryName: "Gehalt",
                    frequency: .monthly,
                    isDue: false
                ),
                BudgetItemSummary(
                    budgetItemId: 3,
                    budgetItemName: "Bonus",
                    monthlyAmount: 500,
                    personId: 1,
                    personName: "Sam",
                    categoryId: 1,
                    categoryName: "Gehalt",
                    frequency: .oneTime,
                    isDue: false
                ),
                BudgetItemSummary(
                    budgetItemId: 1,
                    budgetItemName: "Kindergeld",
                    monthlyAmount: 250,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 2,
                    categoryName: "Familie",
                    frequency: .monthly,
                    isDue: false
                ),
            ],
            incomeByPerson: [
                PersonAmountSummary(personId: nil, personName: "Gemeinsam", monthlyAmount: 250),
                PersonAmountSummary(personId: 1, personName: "Sam", monthlyAmount: 3500),
            ],
            expenseItems: []
        )

        let groups = OverviewGrouping.incomeGroups(from: summary)

        XCTAssertEqual(groups.map(\.name), ["Gemeinsam", "Sam"])
        XCTAssertEqual(groups[0].total, 250)
        XCTAssertEqual(groups[1].total, 3500)
        XCTAssertEqual(groups[1].items.map(\.name), ["Bonus", "Gehalt"])
        XCTAssertTrue(groups[1].items[0].isOneTime)
        XCTAssertFalse(groups[1].items[1].isOneTime)
    }

    func testExpenseGroupsSortByCategoryRankAndComputeHighlights() {
        let summary = makeSummary(
            incomeItems: [],
            incomeByPerson: [],
            expenseItems: [
                BudgetItemSummary(
                    budgetItemId: 10,
                    budgetItemName: "Versicherung",
                    monthlyAmount: 50,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 2,
                    categoryName: "Fixkosten",
                    frequency: .yearly,
                    isDue: false
                ),
                BudgetItemSummary(
                    budgetItemId: 10,
                    budgetItemName: "Versicherung (faellig)",
                    monthlyAmount: 600,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 2,
                    categoryName: "Fixkosten",
                    frequency: .yearly,
                    isDue: true
                ),
                BudgetItemSummary(
                    budgetItemId: 11,
                    budgetItemName: "Miete",
                    monthlyAmount: 1400,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 1,
                    categoryName: "Wohnen",
                    frequency: .monthly,
                    isDue: false
                ),
                BudgetItemSummary(
                    budgetItemId: 12,
                    budgetItemName: "Nebenkosten Erstattung",
                    monthlyAmount: -120,
                    personId: 1,
                    personName: "Alex",
                    categoryId: 3,
                    categoryName: "Sonstiges",
                    frequency: .oneTime,
                    isDue: false
                ),
            ]
        )

        let ranks: [Int64: Int] = [1: 1, 2: 2, 3: 3]
        let groups = OverviewGrouping.expenseGroups(from: summary) { categoryId, _ in
            categoryId.flatMap { ranks[$0] } ?? Int.max
        }

        XCTAssertEqual(groups.map(\.name), ["Gemeinsam", "Alex"])
        XCTAssertEqual(groups[0].categories.map(\.name), ["Wohnen", "Fixkosten"])
        XCTAssertEqual(groups[0].categories[0].total, 1400)
        XCTAssertEqual(groups[0].categories[0].highlight, .none)
        XCTAssertEqual(groups[0].categories[1].total, 650)
        XCTAssertEqual(groups[0].categories[1].highlight, .negative)
        XCTAssertEqual(groups[0].categories[1].items.count, 2)
        // Ensure both regular and due rows for the same budgetItemId have distinct IDs
        XCTAssertNotEqual(groups[0].categories[1].items[0].id, groups[0].categories[1].items[1].id)
        XCTAssertEqual(groups[0].total, 2050)

        XCTAssertEqual(groups[1].categories[0].highlight, .positive)
        XCTAssertEqual(groups[1].categories[0].items[0].highlight, .positive)
    }

    func testDueExpensesFilterNormalizeSortAndSum() {
        let summary = makeSummary(
            incomeItems: [],
            incomeByPerson: [],
            expenseItems: [
                BudgetItemSummary(
                    budgetItemId: 10,
                    budgetItemName: "Versicherung",
                    monthlyAmount: 50,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 2,
                    categoryName: "Fixkosten",
                    frequency: .yearly,
                    isDue: false
                ),
                BudgetItemSummary(
                    budgetItemId: 10,
                    budgetItemName: "Versicherung (faellig)",
                    monthlyAmount: 600,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 2,
                    categoryName: "Fixkosten",
                    frequency: .yearly,
                    isDue: true
                ),
                BudgetItemSummary(
                    budgetItemId: 11,
                    budgetItemName: "KFZ-Steuer (fällig)",
                    monthlyAmount: 150,
                    personId: 1,
                    personName: "Alex",
                    categoryId: 3,
                    categoryName: "Auto",
                    frequency: .yearly,
                    isDue: true
                ),
                BudgetItemSummary(
                    budgetItemId: 12,
                    budgetItemName: "Gewerkschaft (faellig)",
                    monthlyAmount: 90,
                    personId: nil,
                    personName: "",
                    categoryId: nil,
                    categoryName: "Uncategorized",
                    frequency: .quarterly,
                    isDue: true
                ),
                BudgetItemSummary(
                    budgetItemId: 13,
                    budgetItemName: "Einmalige Reparatur",
                    monthlyAmount: 200,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 3,
                    categoryName: "Auto",
                    frequency: .oneTime,
                    isDue: false
                ),
                BudgetItemSummary(
                    budgetItemId: 14,
                    budgetItemName: "Gutschrift (faellig)",
                    monthlyAmount: -40,
                    personId: 2,
                    personName: "Sam",
                    categoryId: nil,
                    categoryName: "",
                    frequency: .unknown,
                    isDue: true
                ),
            ]
        )

        let result = OverviewGrouping.dueExpenses(from: summary)

        XCTAssertEqual(result.items.map(\.name), ["Gewerkschaft", "Versicherung", "KFZ-Steuer", "Gutschrift"])
        XCTAssertEqual(result.items.map(\.personName), ["Gemeinsam", "Gemeinsam", "Alex", "Sam"])
        XCTAssertEqual(
            result.items.map(\.subtitle),
            [
                "Gemeinsam · Quartalsweise",
                "Gemeinsam · Fixkosten · Jährlich",
                "Alex · Auto · Jährlich",
                "Sam",
            ]
        )
        XCTAssertEqual(result.items.map(\.highlight), [.negative, .negative, .negative, .positive])
        XCTAssertEqual(result.total, 800)
    }

    func testDueExpensesReturnsEmptyWhenNoneAreDue() {
        let summary = makeSummary(
            incomeItems: [],
            incomeByPerson: [],
            expenseItems: [
                BudgetItemSummary(
                    budgetItemId: 1,
                    budgetItemName: "Miete",
                    monthlyAmount: 1200,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 1,
                    categoryName: "Wohnen",
                    frequency: .monthly,
                    isDue: false
                )
            ]
        )

        let result = OverviewGrouping.dueExpenses(from: summary)

        XCTAssertTrue(result.items.isEmpty)
        XCTAssertEqual(result.total, .zero)
    }

    func testDueExpensesAssignUniqueIdsForDuplicateNamesWithoutBudgetItemId() {
        let summary = makeSummary(
            incomeItems: [],
            incomeByPerson: [],
            expenseItems: [
                BudgetItemSummary(
                    budgetItemId: nil,
                    budgetItemName: "Beitrag (faellig)",
                    monthlyAmount: 100,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 1,
                    categoryName: "Fixkosten",
                    frequency: .halfYearly,
                    isDue: true
                ),
                BudgetItemSummary(
                    budgetItemId: nil,
                    budgetItemName: "Beitrag (faellig)",
                    monthlyAmount: 200,
                    personId: nil,
                    personName: "Gemeinsam",
                    categoryId: 1,
                    categoryName: "Fixkosten",
                    frequency: .halfYearly,
                    isDue: true
                ),
            ]
        )

        let result = OverviewGrouping.dueExpenses(from: summary)

        XCTAssertEqual(result.items.count, 2)
        XCTAssertNotEqual(result.items[0].id, result.items[1].id)
        XCTAssertEqual(result.total, 300)
    }

    private func makeSummary(
        incomeItems: [BudgetItemSummary],
        incomeByPerson: [PersonAmountSummary],
        expenseItems: [BudgetItemSummary]
    ) -> MonthlySummaryResponse {
        MonthlySummaryResponse(
            totalHouseholdIncome: 3750,
            totalHouseholdIncomeRecurring: 3250,
            totalHouseholdExpenditure: 1930,
            totalHouseholdDueExpenses: 600,
            householdBudgetBalance: 1820,
            sharedHouseholdBudgetBalanceWithoutOneTimeIncome: 1320,
            expensesByCategory: [],
            incomeByCategory: [],
            incomeByBudgetItem: incomeItems,
            incomeByPerson: incomeByPerson,
            expensesByPerson: [],
            expensesByBudgetItem: expenseItems,
            sharedHouseholdIncomeTotal: 250,
            sharedHouseholdExpenditureTotal: 1450,
            sharedHouseholdDueExpensesTotal: 600,
            personalHouseholdDueExpensesTotal: 0,
            sharedHouseholdReserveShare: 0,
            budgetPerPerson: 660,
            costSplit: []
        )
    }
}
