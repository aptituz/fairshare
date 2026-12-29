// Copyright (C) 2026 Patrick Schoenfeld
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
import UIKit
@testable import Fairshare

final class DKBStatementTests: XCTestCase {
    // Use only invented data in these fixtures.
    // CSV column layout cross-checked against https://smartkontoauszug.de/blog/dkb-csv-export
    private let csv = """
        "Girokonto";"DE00 1203 0000 0000 0000 00"

        "Buchungsdatum";"Wertstellung";"Status";"Zahlungspflichtige*r";"Zahlungsempfänger*in";"Verwendungszweck";"Umsatztyp";"IBAN";"Betrag (€)";"Gläubiger-ID";"Mandatsreferenz";"Kundenreferenz"
        01.12.26;01.12.26;Gebucht;Wir;Markt;"Einkauf; Obst";Ausgang;;-12,34;;;
        02.12.26;;Vorgemerkt;Wir;Laden;Karte;Ausgang;;-5,00;;;
        03.12.26;03.12.26;Gebucht;Firma;Wir;Gutschrift;Eingang;;1.234,56;;;
        """

    func testDetectsBankFromAccountInsteadOfCounterparty() throws {
        XCTAssertEqual(StatementBank.detect(iban: "DE00 1203 0000 0000 0000 00"), .dkb)
        XCTAssertNil(StatementBank.detect(iban: "DE00 1203 0000"))
        let otherBank = csv.replacingOccurrences(of: "1203 0000", with: "9999 9999")
            .replacingOccurrences(of: "Ausgang;;", with: "Ausgang;DE00120300000000000000;")
        XCTAssertThrowsError(try DKBStatement.csv(otherBank)) {
            XCTAssertEqual($0 as? DKBStatement.Failure, .unsupportedBank)
        }
    }

    func testCSV() throws {
        let statement = try DKBStatement.csv(csv.replacingOccurrences(of: "\n", with: "\r\n"))
        XCTAssertEqual(
            statement.bookings,
            [
                DKBBooking(date: "2026-12-01", details: "Markt · Einkauf; Obst", cents: -1234),
                DKBBooking(date: "2026-12-03", details: "Firma · Gutschrift", cents: 123456),
            ])
        for invalid in ["31.02.26", "01.13.26"] {
            XCTAssertThrowsError(try DKBStatement.csv(csv.replacingOccurrences(of: "01.12.26", with: invalid)))
        }
        XCTAssertThrowsError(try DKBStatement.csv(csv.replacingOccurrences(of: "-12,34", with: "12.34")))
    }

    // All values are invented. Match the Girokonto table, multiline descriptions and trailing appendix.
    @MainActor private func readFixture(
        closing: String = "1.222,66", debit: String = "-27,34", appendix: String = "Rechnungsabschluss: Anlage 1",
        secondPage: Int = 2, day: String = "03.02.2025"
    ) throws -> DKBStatement {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        try renderer.writePDF(to: url) { context in
            func label(
                _ text: String, _ x: CGFloat, _ y: CGFloat, bold: Bool = false,
                right: Bool = false, color: UIColor = .black
            ) {
                let font = bold ? UIFont.boldSystemFont(ofSize: 9) : UIFont.systemFont(ofSize: 9)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let width = (text as NSString).size(withAttributes: attributes).width
                (text as NSString).draw(at: CGPoint(x: right ? x - width : x, y: y), withAttributes: attributes)
            }
            for page in 1...3 {
                context.beginPage()
                label("DKB", 68, 28, bold: true)
                if page == 1 {
                    for (i, line) in ["Herrn u.Frau", "Nora Muster", "und Jan Muster", "Testweg 42", "00000 Beispielstadt"].enumerated() {
                        label(line, 68, 170 + CGFloat(i * 11))
                    }
                    label("Internes Zeichen:", 427, 170)
                    label("00 00 00", 427, 181)
                }
                let y: CGFloat = page == 1 ? 320 : 100
                label("3. März 2025", 568, y - 45, bold: true, right: true)
                label("Seite \(page == 2 ? secondPage : page) von 3", 568, y - 33, right: true)
                label("Kontoauszug 03/2025", 68, y - 33, bold: true)
                label("Girokonto 0000000000, DE00 1203 0000 0000 0000 00", 68, y - 21, bold: true)
                if page == 3 {
                    label(appendix, 68, y)
                    label("Kontostand am 28.02.2025 1.222,66 EUR", 68, y + 15)
                    continue
                }
                let grid = UIBezierPath()
                for x: CGFloat in [68, 121, 361, 465, 568] {
                    grid.move(to: CGPoint(x: x, y: y))
                    grid.addLine(to: CGPoint(x: x, y: y + 100))
                }
                for offset: CGFloat in [0, 15, 100] {
                    grid.move(to: CGPoint(x: 68, y: y + offset))
                    grid.addLine(to: CGPoint(x: 568, y: y + offset))
                }
                grid.lineWidth = 0.5
                grid.stroke()
                // Draw each logical line as one text run to preserve PDFKit reading order.
                func row(_ day: String, _ details: String, _ soll: String = "", _ haben: String = "", at offset: CGFloat) {
                    let font = UIFont.monospacedSystemFont(ofSize: 8, weight: .regular)
                    let unit = ("0" as NSString).size(withAttributes: [.font: font]).width
                    func pad(_ value: String, to width: CGFloat) -> String {
                        value.padding(toLength: Int((width / unit).rounded()), withPad: " ", startingAt: 0)
                    }
                    let left = pad(day, to: 53) + details
                    let middle = pad(left, to: 392 - CGFloat(soll.count) * unit) + soll
                    let line = pad(middle, to: 496 - CGFloat(haben.count) * unit) + haben
                    (line as NSString).draw(at: CGPoint(x: 70, y: y + offset), withAttributes: [.font: font])
                }
                row("Datum", "Erläuterung", "Betrag Soll EUR", "Betrag Haben EUR", at: 2)
                if page == 1 {
                    row("", "Kontostand am 31.01.2025, Auszug Nr. 1", "", "1.000,00", at: 17)
                    row(day, "Basislastschrift", debit, at: 31)
                    row("", "Musterladen Einkauf", at: 43)
                    row("", "TESTREFERENZ0001", at: 55)
                    row("", "Gläubiger-ID: DE00TEST000000", at: 67)
                } else {
                    row("18.02.2025", "Gutschrift", "", "250,00", at: 17)
                    row("", "Beispiel GmbH", at: 29)
                    row("", "Kontostand am 28.02.2025 um 23:59 Uhr", "", closing, at: 50)
                }
            }
        }
        return try DKBStatement.read(url)
    }

    @MainActor func testInformationPageWithoutAppendixLabel() throws {
        let statement = try readFixture(appendix: "Hinweise zum Kontoauszug")
        XCTAssertEqual(statement.bookings.map(\.cents), [-2734, 25000])
        XCTAssertThrowsError(try readFixture(appendix: "Unbekannte Seite"))
        XCTAssertThrowsError(try readFixture(appendix: "Hinweise zum Kontoauszug Betrag Soll EUR"))
    }

    @MainActor func testPDFBalanceAndLayout() throws {
        XCTAssertThrowsError(try readFixture(closing: "1.222,65")) {
            XCTAssertEqual($0 as? DKBStatement.Failure, .balance)
        }
        XCTAssertThrowsError(try readFixture(debit: ""))
        XCTAssertThrowsError(try readFixture(secondPage: 1))
        XCTAssertThrowsError(try readFixture(day: "30.02.2025"))
        XCTAssertThrowsError(try readFixture(day: "01.03.2025"))
    }

    @MainActor func testPDFFile() throws {
        let statement = try readFixture()
        XCTAssertEqual(statement.iban, "DE00120300000000000000")
        XCTAssertEqual(statement.bookings.map(\.cents), [-2734, 25000])
        XCTAssertEqual(
            statement.bookings.first?.details,
            "Basislastschrift\nMusterladen Einkauf\nTESTREFERENZ0001\nGläubiger-ID: DE00TEST000000")
        XCTAssertEqual(statement.bookings.last?.details, "Gutschrift\nBeispiel GmbH")
    }

    func testOverlapAndPersistence() throws {
        let statement = try DKBStatement.csv(csv)
        let ledger = DKBLedger(iban: statement.iban, bookings: statement.bookings)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("ledger.json")
        try ledger.save(url)
        let loaded = try XCTUnwrap(DKBLedger.load(url))
        XCTAssertEqual(try loaded.additions(from: statement), [])
        let twice = DKBStatement(iban: statement.iban, bookings: statement.bookings + statement.bookings)
        XCTAssertEqual(try loaded.additions(from: twice), statement.bookings)
        XCTAssertThrowsError(try loaded.additions(from: .init(iban: "other", bookings: statement.bookings)))
    }
}

extension DKBStatementTests {
    func testSharedStatementIsScopedAndCannotOverwritePendingImport() throws {
        let scope = UUID().uuidString
        let previous = try? StatementInbox.activeScope()
        defer {
            try? StatementInbox.remove(scope)
            try? StatementInbox.activate(previous)
        }
        try StatementInbox.activate(scope)
        let statement = try DKBStatement.csv(csv)
        try StatementInbox.submit(statement, scope: scope)
        XCTAssertEqual(try StatementInbox.pending(scope)?.bookings, statement.bookings)
        XCTAssertNil(try StatementInbox.pending(UUID().uuidString))
        XCTAssertThrowsError(try StatementInbox.submit(statement, scope: scope))
        try StatementInbox.activate(nil)
        XCTAssertThrowsError(try StatementInbox.submit(statement, scope: scope))
        try StatementInbox.remove(scope)
        XCTAssertNil(try StatementInbox.pending(scope))
    }
}

extension DKBStatementTests {
    func testMigrationDraftAndStaleWrite() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger")
        let rules = directory.appendingPathComponent("rules")
        let booking = DKBBooking(date: "2025-01-01", details: "Test", cents: -100)
        try DKBLedger(iban: "test", bookings: [booking, booking]).save(file)
        var profile = CategorizationProfile()
        profile.bookingOverrides[TransactionCategorizer.bookingKeys(for: [booking, booking])[1]] = .ignored
        try profile.save(rules)
        let base = try XCTUnwrap(DKBLedger.open(file, legacyRules: rules))
        let keys = TransactionCategorizer.bookingKeys(for: base.bookings)
        XCTAssertNotEqual(keys[0], keys[1])
        XCTAssertEqual(base.profile?.bookingOverrides[keys[1]], .ignored)
        let other = DKBBooking(date: booking.date, details: "Different format", cents: -100).identified()
        let draft = DKBLedger(iban: base.iban, bookings: [other])
        XCTAssertEqual(base.possibleMatches(for: draft.bookings).count, 1)
        var edited = try XCTUnwrap(base.profile)
        edited.bookingOverrides[keys[0]] = .ignored
        XCTAssertEqual(try DKBLedger.load(file), base)
        let saved = try DKBLedger.commit(base, draft: draft, profile: edited, file: file)
        XCTAssertEqual(saved.bookings.count, 3)
        XCTAssertEqual(saved.profile, edited)
        XCTAssertThrowsError(try DKBLedger.commit(base, draft: nil, profile: profile, file: file))
        XCTAssertEqual(try DKBLedger.load(file), saved)
    }
}

extension DKBStatementTests {
    func testCounterpartyIdentifiers() throws {
        let iban = "DE09000000000000000001"
        let creditor = "DE00ZZZ00000000001"
        let data = csv.replacingOccurrences(of: "Ausgang;;-12,34;;;", with: "Ausgang;DE09 0000 0000 0000 0000 01;-12,34;\(creditor);;")
        let row = try XCTUnwrap(DKBStatement.csv(data).bookings.first)
        XCTAssertEqual(row.counterpartyIBAN, iban)
        XCTAssertEqual(row.creditorID, creditor)
        XCTAssertNil(DKBBooking.validIBAN(iban, excluding: iban))
        XCTAssertNil(DKBBooking.validIBAN("DE10000000000000000001", excluding: "other"))
        var pdf = DKBBooking(
            date: "2025-01-01", details: "Basislastschrift\nTest\nIBAN: \(iban)\nTEST Gläubiger-ID:\n\(creditor)", cents: -100)
        pdf.readStatementIdentifiers(excluding: "other")
        XCTAssertEqual(pdf.counterpartyIBAN, iban)
        XCTAssertEqual(pdf.creditorID, creditor)
    }
}

extension DKBStatementTests {
    func testResetAllowsReimportWithoutLosingReusableRules() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("ledger")
        let rules = dir.appendingPathComponent("rules")
        let row = DKBBooking(date: "2025-02-01", details: "Test", cents: -100).identified()
        let id = try XCTUnwrap(row.ledgerID).uuidString
        var profile = CategorizationProfile()
        profile.merchantRules["test"] = .ignored
        profile.bookingOverrides[id] = .ignored
        let draft = DKBLedger(iban: "test", bookings: [row])
        let base = try DKBLedger.commit(nil, draft: draft, profile: profile, file: file)
        XCTAssertThrowsError(try DKBLedger.reset(nil, file: file, rulesFile: rules, keepRules: false))
        let retained = try DKBLedger.reset(base, file: file, rulesFile: rules, keepRules: true)
        XCTAssertNil(try DKBLedger.open(file, legacyRules: rules))
        XCTAssertEqual(try CategorizationProfile.load(rules), retained)
        XCTAssertTrue(retained.bookingOverrides.isEmpty)
        XCTAssertEqual(retained.merchantRules, profile.merchantRules)
        let saved = try DKBLedger.commit(nil, draft: draft, profile: retained, file: file)
        XCTAssertEqual(saved.bookings.count, 1)
        _ = try DKBLedger.reset(saved, file: file, rulesFile: rules, keepRules: false)
        XCTAssertNil(try DKBLedger.load(file))
        XCTAssertFalse(FileManager.default.fileExists(atPath: rules.path))
    }
}

extension DKBStatementTests {
    func testStatementLibrarySeparatesSourcesAndRemembersSavedChoice() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = StatementLibrary(root: root, scope: "test")
        let first = library.file(for: "first")
        let second = library.file(for: "second")
        let row = DKBBooking(date: "2025-01-03", details: "Test", cents: -100).identified()
        let old = DKBLedger(iban: "first", bookings: [row])
        try old.save(library.original)
        try library.migrateOriginal()
        let saved = try XCTUnwrap(DKBLedger.load(first))
        XCTAssertNil(saved.profile?.destination)
        XCTAssertEqual(saved.bookings.count, 1)
        XCTAssertNil(try DKBLedger.load(second))
        var draft = try XCTUnwrap(saved.profile)
        draft.destination = .person(7)
        XCTAssertNil(try DKBLedger.load(first)?.profile?.destination)
        _ = try DKBLedger.commit(saved, draft: nil, profile: draft, file: first)
        draft.destination = .bankAccount(7)
        _ = try DKBLedger.commit(nil, draft: DKBLedger(iban: "second", bookings: [row]), profile: draft, file: second)
        XCTAssertEqual(try DKBLedger.load(first)?.profile?.destination, .person(7))
        XCTAssertEqual(try DKBLedger.load(second)?.profile?.destination, .bankAccount(7))
        XCTAssertEqual(try library.sources().count, 2)
        XCTAssertTrue(try StatementLibrary(root: root, scope: "another").sources().isEmpty)
        let account = BankAccountResponse(id: 7, name: "Test", ownerId: 9, startDate: nil, endDate: nil)
        XCTAssertEqual(draft.destination?.owner([account]), 9)
        XCTAssertNil(draft.destination?.name([], []))
        XCTAssertNil(StatementDestination.shared.owner([account]))

        let legacyJSON = Data(#"{"savings":{"_0":7}}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(StatementDestination.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy, .bankAccount(7))
    }
}

extension DKBStatementTests {
    @MainActor private func readTurnover(count: Int = 3, second: Int = 2, day: String = "01.03.2025") throws -> DKBStatement {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        try renderer.writePDF(to: url) { context in
            func label(_ text: String, _ x: CGFloat, _ y: CGFloat) {
                (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: 10)])
            }
            for page in [1, second] {
                context.beginPage()
                label("Seite \(page) von 2", 460, 40)
                if page == 1 {
                    label("Auszug", 60, 100)
                    label("DE00 1203 0000 0000 0000 00", 60, 125)
                    label("Anzahl der Transaktionen: \(count)", 350, 125)
                    label("Zeitraum: 01.03.2025 – 31.03.2025", 350, 145)
                }
                label("Datum", 60, 180)
                label("Erläuterung", 155, 180)
                label("Betrag EUR", 460, 180)
                label(page == 1 ? "04.03.2025" : day, 60, 210)
                if page == 1 { label("03.03.2025", 60, 255) }
                label("Beispielladen", 155, 210)
                label("IBAN DE09000000000000000001", 155, 222)
                if page == 1 { label("Testfirma", 155, 255) }
                label("-4,25", 485, 212)
                if page == 1 { label("1.234,56", 485, 255) }
                label("Deutsche Kreditbank AG", 60, 760)
            }
        }
        return try DKBStatement.read(url)
    }

    @MainActor func testTurnoverPDFWithSingleAmountColumn() throws {
        let statement = try readTurnover()
        XCTAssertEqual(statement.bookings.map(\.cents), [-425, 123456, -425])
        XCTAssertEqual(statement.bookings.map(\.date), ["2025-03-04", "2025-03-03", "2025-03-01"])
        XCTAssertEqual(statement.bookings.first?.counterpartyIBAN, "DE09000000000000000001")
        XCTAssertEqual(statement.bookings[1].details, "Testfirma")
        XCTAssertThrowsError(try readTurnover(count: 4))
        XCTAssertThrowsError(try readTurnover(second: 3))
        XCTAssertThrowsError(try readTurnover(day: "28.02.2025"))
    }
}
