// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class OverviewGroupingTests: XCTestCase {
    func testIncomeGroupsMapServerGroupsAndFlagOneTimeItems() {
        let summary = makeSummary(
            incomeGroups: [
                IncomePersonGroupResponse(
                    personId: nil,
                    personName: "Gemeinsam",
                    total: 250,
                    items: [
                        IncomeItemSummary(
                            budgetItemId: 1,
                            name: "Kindergeld",
                            monthlyAmount: 250,
                            frequency: .monthly
                        )
                    ]
                ),
                IncomePersonGroupResponse(
                    personId: 1,
                    personName: "Sam",
                    total: 3500,
                    items: [
                        IncomeItemSummary(
                            budgetItemId: 3,
                            name: "Bonus",
                            monthlyAmount: 500,
                            frequency: .oneTime
                        ),
                        IncomeItemSummary(
                            budgetItemId: 2,
                            name: "Gehalt",
                            monthlyAmount: 3000,
                            frequency: .monthly
                        ),
                    ]
                ),
            ],
            expenseGroups: []
        )

        let groups = OverviewGrouping.incomeGroups(from: summary)

        XCTAssertEqual(groups.map(\.name), ["Gemeinsam", "Sam"])
        XCTAssertEqual(groups[0].total, 250)
        XCTAssertEqual(groups[1].total, 3500)
        XCTAssertEqual(groups[1].items.map(\.name), ["Bonus", "Gehalt"])
        XCTAssertTrue(groups[1].items[0].isOneTime)
        XCTAssertFalse(groups[1].items[1].isOneTime)
    }

    func testExpenseGroupsMapCategoriesAndComputeHighlights() {
        let summary = makeSummary(
            incomeGroups: [],
            expenseGroups: [
                ExpensePersonGroupResponse(
                    personId: nil,
                    personName: "Gemeinsam",
                    total: 2050,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: 1,
                            categoryName: "Wohnen",
                            rank: 1,
                            total: 1400,
                            hasOneTimeOrDue: false,
                            oneTimeDelta: 0,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 11,
                                    name: "Miete",
                                    monthlyAmount: 1400,
                                    frequency: .monthly,
                                    isDue: false
                                )
                            ]
                        ),
                        ExpenseCategoryGroupResponse(
                            categoryId: 2,
                            categoryName: "Fixkosten",
                            rank: 2,
                            total: 650,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: 600,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 10,
                                    name: "Versicherung",
                                    monthlyAmount: 50,
                                    frequency: .yearly,
                                    isDue: false
                                ),
                                ExpenseItemSummary(
                                    budgetItemId: 10,
                                    name: "Versicherung (faellig)",
                                    monthlyAmount: 600,
                                    frequency: .yearly,
                                    isDue: true
                                ),
                            ]
                        ),
                    ]
                ),
                ExpensePersonGroupResponse(
                    personId: 1,
                    personName: "Alex",
                    total: -120,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: 3,
                            categoryName: "Sonstiges",
                            rank: 3,
                            total: -120,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: -120,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 12,
                                    name: "Nebenkosten Erstattung",
                                    monthlyAmount: -120,
                                    frequency: .oneTime,
                                    isDue: false
                                )
                            ]
                        )
                    ]
                ),
            ]
        )

        let groups = OverviewGrouping.expenseGroups(from: summary)

        XCTAssertEqual(groups.map(\.name), ["Gemeinsam", "Alex"])
        XCTAssertEqual(groups[0].categories.map(\.name), ["Wohnen", "Fixkosten"])
        XCTAssertEqual(groups[0].categories[0].total, 1400)
        XCTAssertEqual(groups[0].categories[0].highlight, .none)
        XCTAssertEqual(groups[0].categories[1].total, 650)
        XCTAssertEqual(groups[0].categories[1].highlight, .negative)
        XCTAssertEqual(groups[0].categories[1].items.count, 2)
        XCTAssertNotEqual(groups[0].categories[1].items[0].id, groups[0].categories[1].items[1].id)
        XCTAssertEqual(groups[0].total, 2050)

        XCTAssertEqual(groups[1].categories[0].highlight, .positive)
        XCTAssertEqual(groups[1].categories[0].items[0].highlight, .positive)
    }

    func testDueExpensesFilterNormalizeSortAndSum() {
        let summary = makeSummary(
            incomeGroups: [],
            expenseGroups: [
                ExpensePersonGroupResponse(
                    personId: nil,
                    personName: "Gemeinsam",
                    total: 850,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: 2,
                            categoryName: "Fixkosten",
                            rank: 2,
                            total: 650,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: 600,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 10,
                                    name: "Versicherung",
                                    monthlyAmount: 50,
                                    frequency: .yearly,
                                    isDue: false
                                ),
                                ExpenseItemSummary(
                                    budgetItemId: 10,
                                    name: "Versicherung (faellig)",
                                    monthlyAmount: 600,
                                    frequency: .yearly,
                                    isDue: true
                                ),
                            ]
                        ),
                        ExpenseCategoryGroupResponse(
                            categoryId: 3,
                            categoryName: "Auto",
                            rank: 3,
                            total: 200,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: 200,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 13,
                                    name: "Einmalige Reparatur",
                                    monthlyAmount: 200,
                                    frequency: .oneTime,
                                    isDue: false
                                )
                            ]
                        ),
                    ]
                ),
                ExpensePersonGroupResponse(
                    personId: nil,
                    personName: "",
                    total: 90,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: nil,
                            categoryName: "Uncategorized",
                            rank: Int.max,
                            total: 90,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: 90,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 12,
                                    name: "Gewerkschaft (faellig)",
                                    monthlyAmount: 90,
                                    frequency: .quarterly,
                                    isDue: true
                                )
                            ]
                        )
                    ]
                ),
                ExpensePersonGroupResponse(
                    personId: 1,
                    personName: "Alex",
                    total: 150,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: 3,
                            categoryName: "Auto",
                            rank: 3,
                            total: 150,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: 150,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 11,
                                    name: "KFZ-Steuer (fällig)",
                                    monthlyAmount: 150,
                                    frequency: .yearly,
                                    isDue: true
                                )
                            ]
                        )
                    ]
                ),
                ExpensePersonGroupResponse(
                    personId: 2,
                    personName: "Sam",
                    total: -40,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: nil,
                            categoryName: "",
                            rank: Int.max,
                            total: -40,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: -40,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 14,
                                    name: "Gutschrift (faellig)",
                                    monthlyAmount: -40,
                                    frequency: .unknown,
                                    isDue: true
                                )
                            ]
                        )
                    ]
                ),
            ]
        )

        let result = OverviewGrouping.dueExpenses(from: summary, personId: 1)
        XCTAssertEqual(result.groups.map(\.name), ["Gemeinsam", "Alex"])
        XCTAssertEqual(result.items.map(\.name), ["Gewerkschaft", "Versicherung", "KFZ-Steuer"])
        XCTAssertEqual(result.items.map(\.subtitle), ["Quartalsweise", "Fixkosten · Jährlich", "Auto · Jährlich"])
        XCTAssertEqual(result.groups.map(\.total), [690, 150])
        XCTAssertEqual(result.total, 840)

        let shared = OverviewGrouping.dueExpenses(from: summary, personId: nil)
        XCTAssertEqual(shared.groups.map(\.name), ["Gemeinsam"])
        XCTAssertEqual(shared.total, 690)

        let other = OverviewGrouping.dueExpenses(from: summary, personId: 2)
        XCTAssertEqual(other.groups.map(\.name), ["Gemeinsam", "Sam"])
        XCTAssertEqual(other.items.last?.highlight, .positive)
        XCTAssertEqual(other.groups.map(\.total), [690, -40])
        XCTAssertEqual(other.total, 650)
    }

    func testDueExpensesReturnsEmptyWhenNoneAreDue() {
        let summary = makeSummary(
            incomeGroups: [],
            expenseGroups: [
                ExpensePersonGroupResponse(
                    personId: nil,
                    personName: "Gemeinsam",
                    total: 1200,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: 1,
                            categoryName: "Wohnen",
                            rank: 1,
                            total: 1200,
                            hasOneTimeOrDue: false,
                            oneTimeDelta: 0,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: 1,
                                    name: "Miete",
                                    monthlyAmount: 1200,
                                    frequency: .monthly,
                                    isDue: false
                                )
                            ]
                        )
                    ]
                )
            ]
        )

        let result = OverviewGrouping.dueExpenses(from: summary, personId: nil)

        XCTAssertTrue(result.items.isEmpty)
        XCTAssertEqual(result.total, .zero)
    }

    func testDueExpensesAssignUniqueIdsForDuplicateNamesWithoutBudgetItemId() {
        let summary = makeSummary(
            incomeGroups: [],
            expenseGroups: [
                ExpensePersonGroupResponse(
                    personId: nil,
                    personName: "Gemeinsam",
                    total: 300,
                    categories: [
                        ExpenseCategoryGroupResponse(
                            categoryId: 1,
                            categoryName: "Fixkosten",
                            rank: 1,
                            total: 300,
                            hasOneTimeOrDue: true,
                            oneTimeDelta: 300,
                            items: [
                                ExpenseItemSummary(
                                    budgetItemId: nil,
                                    name: "Beitrag (faellig)",
                                    monthlyAmount: 100,
                                    frequency: .halfYearly,
                                    isDue: true
                                ),
                                ExpenseItemSummary(
                                    budgetItemId: nil,
                                    name: "Beitrag (faellig)",
                                    monthlyAmount: 200,
                                    frequency: .halfYearly,
                                    isDue: true
                                ),
                            ]
                        )
                    ]
                )
            ]
        )

        let result = OverviewGrouping.dueExpenses(from: summary, personId: nil)

        XCTAssertEqual(result.items.count, 2)
        XCTAssertNotEqual(result.items[0].id, result.items[1].id)
        XCTAssertEqual(result.total, 300)
    }

    private func makeSummary(
        incomeGroups: [IncomePersonGroupResponse],
        expenseGroups: [ExpensePersonGroupResponse]
    ) -> MonthlySummaryResponse {
        MonthlySummaryResponse(
            totalHouseholdIncome: 3750,
            totalHouseholdExpenditure: 1930,
            householdBudgetBalance: 1820,
            incomeGroups: incomeGroups,
            expenseGroups: expenseGroups
        )
    }
}
