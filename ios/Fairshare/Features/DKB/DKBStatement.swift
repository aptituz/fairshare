// Copyright (C) 2026 Patrick Schoenfeld
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import PDFKit

enum StatementBank: String, Sendable {
    case dkb = "DKB"

    static func detect(iban: String) -> Self? {
        let compact = iban.filter { !$0.isWhitespace }.uppercased()
        guard compact.wholeMatch(of: #/DE[0-9]{20}/#) != nil else { return nil }
        switch compact.dropFirst(4).prefix(8) {
        case "12030000": return .dkb
        default: return nil
        }
    }
}

struct DKBBooking: Codable, Hashable, Sendable {
    let date: String
    let details: String
    let cents: Int64
    var ledgerID: UUID?
    var reference: String?
    // Empty means the CSV explicitly had no counterparty. Older rows use details.
    var statementParty: String?
    var counterpartyIBAN: String?
    var creditorID: String?

    static func validIBAN(_ raw: String, excluding own: String) -> String? {
        let value = raw.uppercased().filter { !$0.isWhitespace }
        guard value != own, value.wholeMatch(of: #/[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}/#) != nil,
            !value.hasPrefix("DE") || value.wholeMatch(of: #/DE[0-9]{20}/#) != nil
        else { return nil }
        var remainder = 0
        for char in (value.dropFirst(4) + value.prefix(4)).utf8 {
            let digit = Int(char)
            remainder = digit <= 57 ? (remainder * 10 + digit - 48) % 97 : (remainder * 100 + digit - 55) % 97
        }
        return remainder == 1 ? value : nil
    }

    static func creditor(_ raw: String) -> String? {
        let value = raw.uppercased().filter { !$0.isWhitespace }
        guard value.wholeMatch(of: #/[A-Z]{2}[0-9]{2}[A-Z0-9]{3}[A-Z0-9]{1,28}/#) != nil,
            !value.hasPrefix("DE") || value.wholeMatch(of: #/DE[0-9]{2}[A-Z0-9]{3}[0-9]{11}/#) != nil
        else { return nil }
        return value
    }

    mutating func readStatementIdentifiers(excluding own: String) {
        guard details.contains("\n") else { return }
        let lines = details.split(separator: "\n").dropFirst()
        let accounts = lines.compactMap { line -> String? in
            guard let match = line.wholeMatch(of: #/(?i)\s*(?:IBAN\s*:?\s*)?([A-Z]{2}[0-9]{2}[ A-Z0-9]+)\s*/#) else { return nil }
            return Self.validIBAN(String(match.1), excluding: own)
        }
        if accounts.count == 1 { counterpartyIBAN = accounts.first }
        let creditors = details.matches(of: #/(?i)\bGl(?:ä|ae)ubiger-ID:\s*([A-Z]{2}[0-9]{2}[A-Z0-9]{4,31})(?![A-Z0-9])/#)
            .compactMap { Self.creditor(String($0.1)) }
        if creditors.count == 1 { creditorID = creditors.first }
    }

    func identified() -> Self {
        var copy = self
        copy.ledgerID = UUID()
        return copy
    }

    var content: Self {
        var copy = self
        copy.ledgerID = nil
        copy.statementParty = nil
        return copy
    }
}

struct DKBStatement: Codable, Sendable {
    let iban: String
    let bookings: [DKBBooking]

    enum Failure: String, LocalizedError {
        case pages = "Seiten fehlen oder sind vertauscht. Bitte den vollständigen Originalauszug auswählen."
        case row = "Eine Buchungszeile ist nicht eindeutig lesbar. Bitte den CSV-Export verwenden."
        case format = "Dateiformat nicht erkannt. Bitte einen Kontoauszug oder Umsatzexport mit IBAN auswählen."
        case unsupportedBank = "Diese Bank wird noch nicht unterstützt. Derzeit ist der Import für DKB-Girokonten verfügbar."
        case pdf = "PDF nicht lesbar oder Layout unbekannt. Bitte einen CSV-Export verwenden."
        case balance = "Der Endsaldo stimmt nicht mit den Buchungen überein."
        case empty = "Keine gebuchten Umsätze gefunden."
        case size = "Die Datei ist größer als 10 MB."
        case account = "Die IBAN des Auszugs stimmt nicht mit dem ausgewählten Konto überein."
        var errorDescription: String? { rawValue }
    }

    static func read(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let limit = 10 * 1024 * 1024
        let data = try file.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw Failure.size }
        if data.starts(with: "%PDF".utf8) {
            guard let document = PDFDocument(data: data), !document.isLocked,
                (1...100).contains(document.pageCount)
            else { throw Failure.pdf }
            return try pdf(document)
        }
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        else { throw Failure.format }
        return try csv(text)
    }

    private static func account(_ text: String) throws -> String {
        let compact = text.replacingOccurrences(of: " ", with: "")
        guard let range = compact.range(of: #"DE[0-9]{20}(?![0-9])"#, options: .regularExpression)
        else { throw Failure.format }
        let iban = String(compact[range])
        guard StatementBank.detect(iban: iban) == .dkb else { throw Failure.unsupportedBank }
        return iban
    }

    private static func amount(_ value: String) throws -> Int64 {
        guard value.wholeMatch(of: #/[-+]?(?:[0-9]{1,10}|[0-9]{1,3}(?:\.[0-9]{3}){1,2}),[0-9]{2}/#) != nil,
            let cents = Int64(value.filter { $0 != "." && $0 != "," })
        else { throw Failure.format }
        return cents
    }

    private static func date(_ value: String) throws -> String {
        let parts = value.split(separator: ".").compactMap { Int($0) }
        guard value.wholeMatch(of: #/[0-9]{2}\.[0-9]{2}\.(?:[0-9]{2}|[0-9]{4})/#) != nil,
            parts.count == 3
        else { throw Failure.format }
        let year = parts[2] < 100 ? 2000 + parts[2] : parts[2]
        let components = DateComponents(
            calendar: Calendar(identifier: .gregorian), year: year,
            month: parts[1], day: parts[0])
        guard components.isValidDate else { throw Failure.format }
        return String(format: "%04d-%02d-%02d", year, parts[1], parts[0])
    }

    private static func csvRows(_ text: String) throws -> [[String]] {
        var rows = [[String]]()
        var row = [String]()
        var field = ""
        var quoted = false
        var chars = text.drop(while: { $0 == "\u{feff}" })[...]
        while let char = chars.popFirst() {
            if char == "\"" {
                if quoted && chars.first == "\"" {
                    field.append(char)
                    chars.removeFirst()
                } else {
                    quoted.toggle()
                }
            } else if !quoted && (char == ";" || char.isNewline) {
                row.append(field.trimmingCharacters(in: .whitespaces))
                field = ""
                if char.isNewline {
                    rows.append(row)
                    row = []
                }
            } else {
                field.append(char)
            }
        }
        guard !quoted else { throw Failure.format }
        rows.append(row + [field])
        return rows
    }

    private static func customerReference(_ header: [String], fields: [String]) -> String? {
        guard let index = header.firstIndex(of: "Kundenreferenz") else { return nil }
        let value = fields[index]
        return ["", "NOTPROVIDED", "NONREF"].contains(value.uppercased()) ? nil : value
    }

    static func csv(_ text: String) throws -> Self {
        let rows = try csvRows(text)
        guard let index = rows.firstIndex(where: { $0.contains("Buchungsdatum") }),
            let metadata = rows[..<index].first(where: { $0.first?.contains("Girokonto") == true })
        else { throw Failure.format }
        let iban = try account(metadata.joined())
        let header = rows[index]
        func column(_ name: String) throws -> Int {
            guard header.filter({ $0 == name }).count == 1, let i = header.firstIndex(of: name) else { throw Failure.format }
            return i
        }
        let day = try column("Buchungsdatum")
        let status = try column("Status")
        let debit = try column("Zahlungspflichtige*r")
        let credit = try column("Zahlungsempfänger*in")
        let purpose = try column("Verwendungszweck")
        let amountIndex = try column("Betrag (€)")
        guard header.filter({ $0 == "IBAN" }).count <= 1,
            header.filter({ $0 == "Gläubiger-ID" }).count <= 1
        else { throw Failure.format }
        var bookings = [DKBBooking]()
        for fields in rows.dropFirst(index + 1) where fields.contains(where: { !$0.isEmpty }) {
            guard fields.count == header.count else { throw Failure.format }
            if fields[status].lowercased() == "vorgemerkt" { continue }
            guard fields[status].lowercased() == "gebucht" else { throw Failure.format }
            let cents = try amount(fields[amountIndex])
            let details = [fields[cents < 0 ? credit : debit], fields[purpose]]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            guard !details.isEmpty else { throw Failure.row }
            var booking = try DKBBooking(date: date(fields[day]), details: details, cents: cents)
            let party = fields[cents < 0 ? credit : debit]
            if party.isEmpty || party.contains("/") || party.contains("·") || party.contains("\n") {
                booking.statementParty = party
            }
            booking.counterpartyIBAN = header.firstIndex(of: "IBAN").flatMap { DKBBooking.validIBAN(fields[$0], excluding: iban) }
            booking.creditorID = header.firstIndex(of: "Gläubiger-ID").flatMap { DKBBooking.creditor(fields[$0]) }
            booking.reference = customerReference(header, fields: fields)
            bookings.append(booking)
        }
        guard !bookings.isEmpty else { throw Failure.empty }
        return Self(iban: iban, bookings: bookings)
    }

    // DKB PDFs may put the signed amount after all explanation lines in
    // PDFKit reading order, even though it appears beside the date visually.
    // When PDFKit groups columns instead of rows, select narrow horizontal
    // bands at the glyph baselines to recover the visual reading order.
    private static func visualLines(_ page: PDFPage, turnover: Bool = false) -> [String] {
        let bounds = page.bounds(for: .mediaBox)
        var levels = [CGFloat]()
        for index in 0..<page.numberOfCharacters {
            let rect = page.characterBounds(at: index)
            if !rect.isEmpty && rect.intersects(bounds) { levels.append(rect.midY) }
        }
        // The export uses different font baselines for dates, descriptions and amounts.
        let tolerance: CGFloat = turnover ? 6 : 4
        let radius: CGFloat = turnover ? 3 : 1
        var previous = CGFloat.infinity
        var lines = [String]()
        for y in levels.sorted(by: >) where previous - y > tolerance {
            previous = y
            let band = CGRect(x: bounds.minX, y: y - radius, width: bounds.width, height: 2 * radius)
            if let value = page.selection(for: band)?.string, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append(value.split(whereSeparator: \.isWhitespace).joined(separator: " "))
            }
        }
        return lines
    }

    static func validatePage(_ text: String, index: Int, count: Int) throws {
        guard let marker = text.firstMatch(of: #/Seite\s+([0-9]+)\s+von\s+([0-9]+)\b/#),
            Int(marker.1) == index + 1, Int(marker.2) == count
        else { throw Failure.pages }
    }

    private static func parseTable(
        _ lines: ArraySlice<String>, balances: inout [Int64],
        period: inout [String], bookings: inout [DKBBooking]
    ) throws {
        var pendingDate: String?
        var details = [String]()
        var inlineAmount: Int64?
        func finish() throws {
            guard let pendingDate else { return }
            guard let inlineAmount, !details.isEmpty else { throw Failure.pdf }
            bookings.append(DKBBooking(date: pendingDate, details: details.joined(separator: "\n"), cents: inlineAmount))
        }
        func start(day: Substring, value: Substring) throws {
            try finish()
            guard balances.count == 1 else { throw Failure.pdf }
            pendingDate = try date(String(day))
            inlineAmount = nil
            let description = String(value)
            if let parts = description.wholeMatch(of: #/(.+?)\s+([-+]?[0-9.]+,[0-9]{2})/#) {
                details = [String(parts.1)]
                inlineAmount = try amount(String(parts.2))
            } else {
                details = [description]
            }
        }
        func appendBalance(_ line: String) throws {
            guard let day = line.firstMatch(of: #/Kontostand am ([0-9]{2}\.[0-9]{2}\.[0-9]{4})/#),
                let tail = line.split(separator: " ").last
            else { throw Failure.pdf }
            period.append(try date(String(day.1)))
            balances.append(try amount(String(tail)))
        }
        var closed = false
        for line in lines {
            let dated = line.prefixMatch(of: #/[0-9]{1,2}[.\/-][0-9]{1,2}[.\/-][0-9]{2,4}\b/#) != nil
            if closed {
                if dated { throw Failure.row }
                continue
            }
            if line.hasPrefix("Kontostand am") {
                try finish()
                pendingDate = nil
                try appendBalance(line)
                closed = balances.count == 2
            } else if let match = line.wholeMatch(of: #/([0-9]{2}\.[0-9]{2}\.[0-9]{4})\s+(.+)/#) {
                try start(day: match.1, value: match.2)
            } else if dated
                && (pendingDate == nil
                    || line.prefixMatch(of: #/[0-9]{2}\.[0-9]{2}\.[0-9]{2}\s+\p{L}+\s+[0-9]{2}\.[0-9]{2}\.[0-9]{2}\b/#) == nil)
            {
                throw Failure.row
            } else if pendingDate != nil {
                if line.wholeMatch(of: #/[-+]?[0-9.]+,[0-9]{2}/#) != nil {
                    guard inlineAmount == nil else { throw Failure.pdf }
                    inlineAmount = try amount(line)
                    try finish()
                    pendingDate = nil
                } else {
                    details.append(line)
                }
            } else if line.wholeMatch(of: #/[-+]?[0-9.]+,[0-9]{2}/#) != nil {
                throw Failure.row
            }
        }
        try finish()
    }

    // The DKB Umsatzexport prints account metadata only on the first page.
    // PDFKit groups dates and amounts into separate columns in its text stream.
    private static func turnoverExport(_ document: PDFDocument, first: [String]) throws -> Self {
        guard let header = first.firstIndex(of: "Datum Erläuterung Betrag EUR") else { throw Failure.pdf }
        let metadata = first.prefix(header).joined(separator: " ")
        guard metadata.contains("Auszug"),
            let count = metadata.firstMatch(of: #/Anzahl der Transaktionen:\s*([0-9]+)/#),
            let expected = Int(count.1),
            let range = metadata.firstMatch(of: #/Zeitraum:\s*(\d{2}\.\d{2}\.\d{4})\s*[–-]\s*(\d{2}\.\d{2}\.\d{4})/#)
        else { throw Failure.pdf }
        let iban = try account(metadata)
        let start = try date(String(range.1))
        let end = try date(String(range.2))
        guard start <= end else { throw Failure.row }
        var bookings = [DKBBooking]()
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { throw Failure.pages }
            let lines = index == 0 ? first : visualLines(page, turnover: true)
            guard let marker = lines.first else { throw Failure.pages }
            try validatePage(marker, index: index, count: document.pageCount)
            guard let title = lines.firstIndex(of: "Datum Erläuterung Betrag EUR"),
                index == 0 || title == 1,
                let footer = lines.lastIndex(where: { $0.hasPrefix("Deutsche Kreditbank AG") }),
                footer > title + 1
            else { throw Failure.pdf }
            try appendTurnoverRows(lines[(title + 1)..<footer], period: start...end, bookings: &bookings)
        }
        guard bookings.count == expected else { throw Failure.row }
        guard !bookings.isEmpty else { throw Failure.empty }
        for index in bookings.indices { bookings[index].readStatementIdentifiers(excluding: iban) }
        return Self(iban: iban, bookings: bookings)
    }

    private static func appendTurnoverRows(_ lines: ArraySlice<String>, period: ClosedRange<String>, bookings: inout [DKBBooking]) throws {
        let previousCount = bookings.count
        for line in lines {
            if let row = line.wholeMatch(of: #/(\d{2}\.\d{2}\.\d{4}) (.+) ([-+]?[0-9.]+,[0-9]{2})/#) {
                let day = try date(String(row.1))
                guard period.contains(day) else { throw Failure.row }
                bookings.append(DKBBooking(date: day, details: String(row.2), cents: try amount(String(row.3))))
            } else {
                guard bookings.count > previousCount else { throw Failure.row }
                let last = bookings.removeLast()
                bookings.append(DKBBooking(date: last.date, details: last.details + "\n" + line, cents: last.cents))
            }
        }
    }

    private static func pdf(_ document: PDFDocument) throws -> Self {
        if let page = document.page(at: 0), page.string?.contains("Anzahl der Transaktionen") == true {
            return try turnoverExport(document, first: visualLines(page, turnover: true))
        }
        var iban: String?
        var balances = [Int64]()
        var period = [String]()
        var statementNumber: String?
        var bookings = [DKBBooking]()
        func pageLines(_ index: Int) throws -> ([String], String) {
            guard let page = document.page(at: index), let text = page.string, !text.isEmpty else { throw Failure.pdf }
            try validatePage(text, index: index, count: document.pageCount)
            guard let title = text.firstMatch(of: #/Kontoauszug\s+([0-9]{1,2}\/[0-9]{4})/#),
                statementNumber == nil || statementNumber == String(title.1)
            else { throw Failure.pages }
            statementNumber = String(title.1)
            var lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            if lines.contains(where: { $0.hasPrefix("Datum") && !$0.contains("Betrag Haben EUR") }) {
                lines = visualLines(page)
            }
            guard text.contains("Kontoauszug"),
                let accountLine = lines.first(where: { $0.contains("Girokonto") })
            else { throw Failure.pdf }
            let current = try account(accountLine)
            guard iban == nil || iban == current else { throw Failure.pdf }
            iban = current
            return (lines, text)
        }
        for index in 0..<document.pageCount {
            let (lines, text) = try pageLines(index)
            guard let header = lines.firstIndex(where: { $0.hasPrefix("Datum") }),
                lines[header].contains("Erläuterung"), lines[header].contains("Betrag Soll EUR"),
                lines[header].contains("Betrag Haben EUR")
            else {
                // Only accept informational pages after the closing balance.
                guard balances.count == 2,
                    text.contains("Anlage") || text.contains("Hinweise zum Kontoauszug"),
                    !text.contains("Betrag Soll EUR"), !text.contains("Betrag Haben EUR")
                else { throw Failure.pdf }
                continue
            }
            guard balances.count < 2 else { throw Failure.pdf }
            try parseTable(lines.dropFirst(header + 1), balances: &balances, period: &period, bookings: &bookings)
        }
        guard let iban, balances.count == 2, !bookings.isEmpty else { throw Failure.pdf }
        for index in bookings.indices { bookings[index].readStatementIdentifiers(excluding: iban) }
        guard bookings.allSatisfy({ $0.date >= period[0] && $0.date <= period[1] }) else { throw Failure.row }
        guard bookings.reduce(balances[0], { $0 + $1.cents }) == balances[1] else { throw Failure.balance }
        return Self(iban: iban, bookings: bookings)
    }
}
