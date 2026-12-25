// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class InputHelpersAndModelsTests: XCTestCase {
    func testDecimalInputParserHandlesGermanAndEnglishFormats() {
        XCTAssertEqual(DecimalInputParser.parse("12,50"), Decimal(string: "12.50"))
        XCTAssertEqual(DecimalInputParser.parse("12.50"), Decimal(string: "12.50"))
        XCTAssertEqual(DecimalInputParser.parse("1.234,56"), Decimal(string: "1234.56"))
        XCTAssertEqual(DecimalInputParser.parse("1,234.56"), Decimal(string: "1234.56"))
        XCTAssertEqual(DecimalInputParser.parse(" 250 € "), Decimal(string: "250"))
        XCTAssertNil(DecimalInputParser.parse(""))
        XCTAssertNil(DecimalInputParser.parse("abc"))
    }

    func testISODateHelperMonthBoundaries() {
        let febLeap = YearMonth(year: 2024, month: 2)
        XCTAssertEqual(ISODateHelper.monthStartISOString(for: febLeap), "2024-02-01")
        XCTAssertEqual(ISODateHelper.monthEndISOString(for: febLeap), "2024-02-29")

        let febNormal = YearMonth(year: 2026, month: 2)
        XCTAssertEqual(ISODateHelper.monthEndISOString(for: febNormal), "2026-02-28")

        XCTAssertEqual(ISODateHelper.yearMonth(from: "2026-07-15"), YearMonth(year: 2026, month: 7))
    }

    func testSavingsAccountActiveRange() {
        let account = SavingsAccountResponse(
            id: 1,
            name: "Tagesgeld",
            owner: nil,
            startDate: "2026-02-01",
            endDate: "2026-10-31"
        )
        XCTAssertFalse(account.isActive(on: "2026-01-31"))
        XCTAssertTrue(account.isActive(on: "2026-02-01"))
        XCTAssertTrue(account.isActive(on: "2026-06-15"))
        XCTAssertTrue(account.isActive(on: "2026-10-31"))
        XCTAssertFalse(account.isActive(on: "2026-11-01"))
    }

    func testDecodesHistoryEntryWithBothSuspensionFieldNames() throws {
        let json = """
            {
              "id": 5,
              "name": "Miete",
              "amount": 0.00,
              "type": "EXPENSE",
              "frequency": "MONTHLY",
              "planned": true,
              "categoryCorrection": false,
              "startDate": "2026-03-01",
              "endDate": "2026-04-30",
              "dueDate": null,
              "previousBudgetItemId": null,
              "rootBudgetItemId": 1,
              "category": null,
              "person": null,
              "suspension": true,
              "suspensionId": 42
            }
            """
        let entry = try JSONDecoder().decode(BudgetItemHistoryEntryResponse.self, from: Data(json.utf8))
        XCTAssertTrue(entry.isSuspension)
        XCTAssertEqual(entry.suspensionId, 42)
        XCTAssertTrue(entry.canDelete)
    }
}
