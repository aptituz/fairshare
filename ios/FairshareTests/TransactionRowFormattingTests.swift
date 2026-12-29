// Copyright (C) 2026 Patrick Schoenfeld
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class TransactionRowFormattingTests: XCTestCase {
    func testFormatsGermanShortDate() {
        XCTAssertEqual(TransactionRowFormatting.formattedShortDate("2026-12-23"), "23.12.26")
        XCTAssertEqual(TransactionRowFormatting.formattedShortDate("2026-01-05"), "05.01.26")
        XCTAssertEqual(TransactionRowFormatting.formattedShortDate("invalid"), "invalid")
    }

    func testFormatsSignedGermanAmounts() {
        let credit = TransactionRowFormatting.formattedAmount(cents: 215_603)
        XCTAssertTrue(credit.hasPrefix("+2.156,03"))
        XCTAssertTrue(credit.hasSuffix("€"))

        let debit = TransactionRowFormatting.formattedAmount(cents: -41_500)
        XCTAssertTrue(debit.hasPrefix("−415,00"))
        XCTAssertTrue(debit.hasSuffix("€"))

        let smallDebit = TransactionRowFormatting.formattedAmount(cents: -2_598)
        XCTAssertTrue(smallDebit.hasPrefix("−25,98"))
        XCTAssertTrue(smallDebit.hasSuffix("€"))
    }

    func testExtractsBookingTypeAndSubtitleFromDetails() {
        let debitBooking = DKBBooking(
            date: "2026-12-23",
            details: "Basislastschrift\nMusterstadt Kasse\nReferenz 12345",
            cents: -41_500
        )
        let creditBooking = DKBBooking(
            date: "2026-12-28",
            details: "Echtzeit-Gutschrift\nAlex Beispiel\nMonatsbeitrag",
            cents: 10_000
        )
        let cardBooking = DKBBooking(
            date: "2026-12-23",
            details: "Kartenzahlung Debit\nSupermarkt Beispiel 123",
            cents: -2_598
        )
        let csvBooking = DKBBooking(
            date: "2026-12-23",
            details: "Beispielhaus GmbH · Monatsabrechnung",
            cents: -4_850
        )

        let items = TransactionCategorizer.evaluate(
            bookings: [debitBooking, creditBooking, cardBooking, csvBooking],
            profile: CategorizationProfile()
        )

        XCTAssertEqual(TransactionRowFormatting.subtitle(for: items[0]), "23.12.26 • Lastschrift")
        XCTAssertEqual(TransactionRowFormatting.subtitle(for: items[1]), "28.12.26 • Gutschrift (Echtzeit)")
        XCTAssertEqual(TransactionRowFormatting.subtitle(for: items[2]), "23.12.26 • Kartenzahlung")
        XCTAssertEqual(TransactionRowFormatting.subtitle(for: items[3]), "23.12.26")
    }

    func testDisplayTitleSkipsBookingTypeLineWhenNoMerchantRecognized() {
        let booking = DKBBooking(
            date: "2026-12-23",
            details: "Überweisung\nBeispielkreis Verwaltung\nAktenzeichen 99",
            cents: -4_850
        )
        let csvBooking = DKBBooking(
            date: "2026-12-23",
            details: "Beispielperson · Erstattung",
            cents: 10_000
        )
        let items = TransactionCategorizer.evaluate(
            bookings: [booking, csvBooking],
            profile: CategorizationProfile()
        )

        XCTAssertEqual(TransactionRowFormatting.displayTitle(for: items[0]), "Beispielkreis Verwaltung")
        XCTAssertEqual(TransactionRowFormatting.displayTitle(for: items[1]), "Beispielperson")
    }
}
