// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class BudgetHistoryTests: XCTestCase {
    private let months = ["2025-09", "2025-10", "2025-11", "2025-12", "2026-01", "2026-02"]

    private func request(_ plan: Decimal, type: BudgetItemType = .expense) -> BudgetHistory.Request {
        let item = BudgetItemResponse(
            id: 12, name: "Test", amount: plan, type: type, frequency: .monthly,
            monthlyAmount: plan, planned: true, startDate: "2025-01-01", rootBudgetItemId: 3)
        return .init(
            scope: "test", month: YearMonth(year: 2026, month: 3), owner: nil, type: type, budgets: [item],
            categories: [], persons: [.init(id: 9, name: "Test", username: "test", hasPassword: false)], accounts: [], refresh: UUID())
    }

    private func ledger(_ dates: [String], cents: Int64, owner: Int64? = nil, item: Int64 = 3) -> DKBLedger {
        var profile = CategorizationProfile()
        profile.destination = owner.map(StatementDestination.person) ?? .shared
        let rows = dates.map { month in
            let id = UUID()
            profile.bookingOverrides[id.uuidString] = .budgetItem(id: item, name: "Test", categoryId: nil, categoryName: nil)
            return DKBBooking(date: month + "-12", details: "Test", cents: cents, ledgerID: id)
        }
        return DKBLedger(profile: profile, iban: "DE123", bookings: rows)
    }

    func testSixPriorMonthsNetRefundsAndExcludeOtherPeriodsAndOwners() throws {
        let history = [
            ledger(months, cents: -1000), ledger(["2026-02"], cents: 300, item: 12),
            ledger(["2026-03", "2025-08"], cents: -5000), ledger(months, cents: -5000, owner: 9),
        ]
        XCTAssertEqual(try BudgetHistory.evaluate(for: request(10), ledgers: history).averages, [12: 9.5])
    }

    func testMissingMonthCannotBeFilledByAnotherOwnerOrOlderHistory() throws {
        let history = [ledger(Array(months.dropFirst()) + ["2025-08"], cents: -1000), ledger(months, cents: -1000, owner: 9)]
        XCTAssertTrue(try BudgetHistory.evaluate(for: request(20), ledgers: history).averages.isEmpty)
    }

    func testIncomeEqualAfterRoundingIsHidden() throws {
        let history = [ledger(months, cents: 1000), ledger(["2025-12"], cents: 2)]
        XCTAssertTrue(try BudgetHistory.evaluate(for: request(10, type: .income), ledgers: history).averages.isEmpty)
        XCTAssertEqual(try BudgetHistory.evaluate(for: request(9, type: .income), ledgers: history).averages, [12: 10])
    }

    func testZeroMonthsCountButUnmatchedItemsStayHidden() throws {
        let other = ledger(months, cents: -2000, item: 99)
        XCTAssertTrue(try BudgetHistory.evaluate(for: request(10), ledgers: [other]).averages.isEmpty)
        let single = ledger(["2026-01"], cents: -10000)
        XCTAssertEqual(try BudgetHistory.evaluate(for: request(10), ledgers: [other, single]).averages, [12: Decimal(1667) / 100])
    }

    func testBookingsRemainAvailableWithoutAverageAndStayScoped() throws {
        let ledgers = [
            ledger(["2026-03", "2026-02", "2025-08", "2026-04"], cents: -2000),
            ledger(["2026-03"], cents: 500, item: 12),
            ledger(["2026-03"], cents: -800, owner: 9),
            ledger(["2026-03"], cents: -300, item: 99),
        ]
        let history = try BudgetHistory.evaluate(for: request(20), ledgers: ledgers)
        XCTAssertTrue(history.averages.isEmpty)
        let groups = try XCTUnwrap(history.transactions[12])
        XCTAssertEqual(Set(groups.keys), ["2026-03", "2026-02"])
        XCTAssertEqual(BudgetHistory.net(groups["2026-03"] ?? [], type: .expense), 15)
        XCTAssertEqual(groups["2026-02"]?.count, 1)
    }

    func testSelectedMonthDoesNotAffectPriorAverage() throws {
        let rows = [ledger(months, cents: 1000), ledger(["2026-03"], cents: 90000)]
        let history = try BudgetHistory.evaluate(for: request(10, type: .income), ledgers: rows)
        XCTAssertTrue(history.averages.isEmpty)
        XCTAssertEqual(history.transactions[12]?.count, 7)
        XCTAssertEqual(BudgetHistory.net(history.transactions[12]?["2026-03"] ?? [], type: .income), 900)
    }
}
