// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class YearMonthTests: XCTestCase {
    func testAPIStringAndParsing() {
        let ym = YearMonth(year: 2026, month: 3)
        XCTAssertEqual(ym.apiString, "2026-03")
        XCTAssertEqual(ym.displayTitle, "März 2026")
        XCTAssertEqual(YearMonth(apiString: "2026-03"), ym)
        XCTAssertNil(YearMonth(apiString: "2026-13"))
        XCTAssertNil(YearMonth(apiString: "invalid"))
    }

    func testAddingMonthsAcrossYearBoundaries() {
        let dec = YearMonth(year: 2026, month: 12)
        XCTAssertEqual(dec.adding(months: 1), YearMonth(year: 2027, month: 1))
        XCTAssertEqual(dec.adding(months: -1), YearMonth(year: 2026, month: 11))

        let jan = YearMonth(year: 2026, month: 1)
        XCTAssertEqual(jan.adding(months: -1), YearMonth(year: 2025, month: 12))
        XCTAssertEqual(jan.adding(months: -13), YearMonth(year: 2024, month: 12))
    }
}
