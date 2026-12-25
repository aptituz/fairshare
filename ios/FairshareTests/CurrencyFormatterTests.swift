// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class CurrencyFormatterTests: XCTestCase {
    func testNilReturnsEmDash() {
        XCTAssertEqual(FairshareCurrencyFormatter.format(nil), "—")
    }

    func testFormatsGermanEuroValues() {
        let positive = FairshareCurrencyFormatter.format(Decimal(string: "1234.5"))
        XCTAssertTrue(positive.contains("1.234,50"))
        XCTAssertTrue(positive.contains("€"))

        let zero = FairshareCurrencyFormatter.format(Decimal.zero)
        XCTAssertTrue(zero.contains("0,00"))
        XCTAssertTrue(zero.contains("€"))

        let negative = FairshareCurrencyFormatter.format(Decimal(string: "-42.15"))
        XCTAssertTrue(negative.contains("42,15"))
        XCTAssertTrue(negative.contains("-"))
    }
}
