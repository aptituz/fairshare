// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

@MainActor
final class OverviewComparisonTests: XCTestCase {
    private let summary = MonthlySummaryResponse(
        totalHouseholdIncome: 500, totalHouseholdExpenditure: 130, householdBudgetBalance: 370,
        incomeGroups: [.init(personId: nil, personName: "Gemeinsam", total: 500, items: [])],
        expenseGroups: [
            .init(
                personId: nil, personName: "Gemeinsam", total: 130,
                categories: [
                    .init(
                        categoryId: 7, categoryName: "Versicherung", rank: 1, total: 130, hasOneTimeOrDue: true, oneTimeDelta: 120,
                        items: [
                            .init(budgetItemId: 42, name: "Police", monthlyAmount: 10, frequency: .yearly),
                            .init(budgetItemId: 42, name: "Police", monthlyAmount: 120, frequency: .yearly, isDue: true),
                        ])
                ])
        ])
    private let categories = [
        CategoryResponse(id: 7, name: "Versicherung", type: .expense, rank: 1),
        CategoryResponse(id: 8, name: "Gehalt", type: .income, rank: 2),
    ]

    private func ledger(_ entries: [(Int64, CategoryAssignment?)]) -> DKBLedger {
        var profile = CategorizationProfile()
        let rows = entries.map { cents, assignment in
            let id = UUID()
            profile.bookingOverrides[id.uuidString] = assignment
            return DKBBooking(date: "2026-12-03", details: "Test", cents: cents, ledgerID: id)
        }
        return DKBLedger(profile: profile, iban: "DE123", bookings: rows)
    }

    func testOnlyConfirmedDifferencesReplaceThePlan() {
        typealias Result = OverviewComparison.Result
        XCTAssertFalse(Result(actual: 100, delta: 0, provisional: false).hasDeviation)
        XCTAssertFalse(Result(actual: 90, delta: 10, provisional: true).hasDeviation)
        XCTAssertTrue(Result(actual: 110, delta: -10, provisional: false).hasDeviation)
        XCTAssertTrue(Result(actual: 90, delta: 10, provisional: false).hasDeviation)
    }

    func testMultipleAccountsRefundStableIDAndReserve() async throws {
        let assignment = CategoryAssignment.budgetItem(id: 40, name: "Police", categoryId: 7, categoryName: "Versicherung")
        let budget = BudgetItemResponse(
            id: 42, name: "Police", amount: 120, type: .expense, frequency: .yearly,
            monthlyAmount: 10, planned: true, startDate: "2026-01-01", rootBudgetItemId: 40, categoryId: 7)
        let result = try await OverviewComparison.evaluate(
            [ledger([(-14500, assignment), (1000, assignment), (-10000, .ignored)]), ledger([(52500, .category(id: 8, name: "Gehalt"))])],
            summary: summary, catalog: .init(budgets: [budget], categories: categories, persons: [], accounts: []))
        XCTAssertEqual(result.result(.item(42), plan: 120, expense: true)?.delta, -15)
        XCTAssertEqual(result.dueResult(for: OverviewGrouping.dueExpenses(from: summary, personId: nil))?.actual, 135)
        XCTAssertEqual(result.result(.expenses, plan: 130, expense: true)?.delta, -15)
        XCTAssertEqual(result.result(.income, plan: 500)?.delta, 25)
        XCTAssertEqual(result.result(.balance, plan: 370)?.delta, 10)
        XCTAssertEqual(result.result(.balance, plan: 370)?.provisional, false)
    }

    func testCategoryOnlyDoesNotInventItemOrIncome() async throws {
        let result = try await OverviewComparison.evaluate(
            [ledger([(-9000, .category(id: 7, name: "Versicherung"))])],
            summary: summary, catalog: .init(budgets: [], categories: categories, persons: [], accounts: []))
        XCTAssertNil(result.result(.item(42), plan: 120, expense: true))
        XCTAssertNil(result.result(.income, plan: 500))
        XCTAssertEqual(result.result(.category(nil, 7), plan: 130, expense: true)?.delta, 30)
        XCTAssertEqual(result.result(.balance, plan: 370)?.provisional, true)
    }

    func testUnresolvedBookingKeepsMatchedCategoryVisibleAndHouseholdProvisional() async throws {
        let result = try await OverviewComparison.evaluate(
            [ledger([(-9000, .category(id: 7, name: "Versicherung")), (-1000, nil)])],
            summary: summary, catalog: .init(budgets: [], categories: categories, persons: [], accounts: []))
        XCTAssertEqual(result.result(.category(nil, 7), plan: 130, expense: true)?.hasDeviation, true)
        XCTAssertEqual(result.result(.expenses, plan: 130, expense: true)?.provisional, true)
    }

    func testUnresolvedBookingDoesNotHideMatchedItemOrAnotherOwnersGroup() async throws {
        let assignment = CategoryAssignment.budgetItem(id: 42, name: "Police", categoryId: 7, categoryName: "Versicherung")
        let budget = BudgetItemResponse(
            id: 42, name: "Police", amount: 120, type: .expense, frequency: .yearly,
            monthlyAmount: 10, planned: true, startDate: "2026-01-01", categoryId: 7)
        var personal = ledger([(-500, nil)])
        personal.profile?.destination = .person(9)
        let result = try await OverviewComparison.evaluate(
            [ledger([(-14500, assignment)]), personal], summary: summary,
            catalog: .init(
                budgets: [budget], categories: categories,
                persons: [.init(id: 9, name: "Test", username: "test", hasPassword: false)], accounts: []))
        XCTAssertEqual(result.result(.item(42), plan: 120, expense: true)?.hasDeviation, true)
        XCTAssertEqual(result.result(.expenseGroup(nil), plan: 130, expense: true)?.hasDeviation, true)
        XCTAssertEqual(result.result(.expenses, plan: 130, expense: true)?.hasDeviation, false)
    }

    func testCategoryTransactionsIncludeDirectAndItemAssignmentsOnlyForTheirOwner() async throws {
        let assignment = CategoryAssignment.budgetItem(id: 42, name: "Police", categoryId: 7, categoryName: "Versicherung")
        let category = CategoryAssignment.category(id: 7, name: "Versicherung")
        let budget = BudgetItemResponse(
            id: 42, name: "Police", amount: 120, type: .expense, frequency: .yearly,
            monthlyAmount: 10, planned: true, startDate: "2026-01-01", categoryId: 7)
        var personal = ledger([(-500, category)])
        personal.profile?.destination = .person(9)
        let result = try await OverviewComparison.evaluate(
            [
                ledger([(-1000, assignment), (3000, category), (-4000, .ignored), (-700, nil), (500, .category(id: 8, name: "Gehalt"))]),
                personal,
            ],
            summary: summary,
            catalog: .init(
                budgets: [budget], categories: categories,
                persons: [.init(id: 9, name: "Test", username: "test", hasPassword: false)], accounts: []))
        let assigned = try XCTUnwrap(result.transactions(owner: nil, category: 7, itemID: 42))
        XCTAssertEqual(assigned.bookings.map(\.booking.cents), [-1000])
        XCTAssertEqual(assigned.debits, 10)
        let direct = try XCTUnwrap(result.transactions(owner: nil, category: 7, itemID: nil))
        XCTAssertEqual(direct.bookings.map(\.booking.cents), [3000])
        XCTAssertEqual(direct.credits, 30)
        XCTAssertEqual(direct.netExpense, -30)
        XCTAssertEqual(result.transactions(owner: 9, category: 7, itemID: nil)?.netExpense, 5)
        XCTAssertNil(result.transactions(owner: nil, category: 8, itemID: nil))
    }

    func testSubcategoriesSeparateSiblingsAndKeepRefundsWithTheOriginalItem() async throws {
        let budgets = [Int64(42), 43].map { id in
            BudgetItemResponse(
                id: id, name: "Posten", amount: 20, type: .expense, frequency: .monthly,
                monthlyAmount: 20, planned: true, startDate: "2026-01-01", rootBudgetItemId: id - 10, categoryId: 7)
        }
        let first = CategoryAssignment.budgetItem(id: 32, name: "Posten", categoryId: 7, categoryName: nil)
        let second = CategoryAssignment.budgetItem(id: 33, name: "Posten", categoryId: 7, categoryName: nil)
        let result = try await OverviewComparison.evaluate(
            [ledger([(-2000, first), (-1500, second)]), ledger([(500, first)])],
            summary: summary, catalog: .init(budgets: budgets, categories: categories, persons: [], accounts: []))
        XCTAssertEqual(result.transactions(owner: nil, category: 7, itemID: 42)?.bookings.map(\.booking.cents), [-2000, 500])
        XCTAssertEqual(result.transactions(owner: nil, category: 7, itemID: 43)?.bookings.map(\.booking.cents), [-1500])
        XCTAssertNil(result.transactions(owner: nil, category: 7, itemID: nil))
        XCTAssertEqual(result.result(.category(nil, 7), plan: 130, expense: true)?.actual, 40)
    }

    func testReadOnlyMonthAndAccountScope() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = StatementLibrary(root: root, scope: "alice")
        let other = StatementLibrary(root: root, scope: "bob")
        var saved = ledger([(-123, nil)])
        saved.bookings.append(DKBBooking(date: "2026-11-30", details: "November", cents: -100))
        try saved.save(library.file(for: saved.iban))
        try saved.save(other.file(for: saved.iban))
        let rows = try await library.ledgers(months: ["2026-12"])
        XCTAssertEqual(rows.flatMap(\.bookings).map(\.cents), [-123])
        XCTAssertEqual(try DKBLedger.load(library.file(for: saved.iban)), saved)
    }
}
