// Copyright (C) 2026 Patrick Schoenfeld
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct DKBLedger: Codable, Equatable {
    var profile: CategorizationProfile?
    var revision: UUID?

    enum Conflict: LocalizedError {
        case stale
        var errorDescription: String? { "Daten wurden geändert. Bitte Umsätze erneut öffnen." }
    }

    // Migrate old occurrence-based assignments in the same atomic file as the IDs.
    static func open(_ file: URL, legacyRules: URL) throws -> Self? {
        guard var ledger = try load(file) else { return nil }
        if ledger.revision == nil {
            var profile = try ledger.profile ?? CategorizationProfile.load(legacyRules)
            let old = TransactionCategorizer.bookingKeys(for: ledger.bookings)
            var migrated = [String: CategoryAssignment]()
            for index in ledger.bookings.indices {
                let id = UUID()
                ledger.bookings[index].ledgerID = id
                migrated[id.uuidString] = profile.bookingOverrides[old[index]]
            }
            profile.bookingOverrides = migrated
            ledger.profile = profile
            ledger.revision = UUID()
            try ledger.save(file)
        }
        if FileManager.default.fileExists(atPath: legacyRules.path) {
            try FileManager.default.removeItem(at: legacyRules)
        }
        for index in ledger.bookings.indices {
            ledger.bookings[index].readStatementIdentifiers(excluding: ledger.iban)
        }
        ledger.profile?.migrateMerchantNames()
        return ledger
    }

    static func reset(_ base: Self?, file: URL, rulesFile: URL, keepRules: Bool) throws -> CategorizationProfile {
        let current = try load(file)
        guard current?.revision == base?.revision, current?.iban == base?.iban else { throw Conflict.stale }
        var retained = CategorizationProfile()
        if keepRules {
            guard let base, let saved = base.profile else { throw Conflict.stale }
            retained = saved
            retained.bookingOverrides.removeAll()
            for booking in base.bookings {
                if let id = booking.ledgerID { retained.corrections?.removeValue(forKey: id.uuidString) }
            }
            try retained.save(rulesFile)
        } else if FileManager.default.fileExists(atPath: rulesFile.path) {
            try FileManager.default.removeItem(at: rulesFile)
        }
        if current != nil { try FileManager.default.removeItem(at: file) }
        return retained
    }

    // Store account-link intent and bookings in the same atomic write, before any network request.
    static func saveImport(_ base: Self?, draft: Self, profile: CategorizationProfile, name: String?, file: URL) throws -> Self {
        var queued = profile
        queued.pendingBankAccountLink = true
        queued.pendingBankAccountName = name
        return try commit(base, draft: draft, profile: queued, file: file)
    }

    static func commit(_ base: Self?, draft: Self?, profile: CategorizationProfile, file: URL) throws -> Self {
        let current = try load(file)
        guard current?.revision == base?.revision, current?.iban == base?.iban,
            var result = base ?? draft
        else { throw Conflict.stale }
        if base != nil, let draft {
            guard result.iban == draft.iban else { throw DKBStatement.Failure.account }
            result.bookings.append(contentsOf: draft.bookings)
        }
        result.bookings.sort { $0.date > $1.date }
        result.profile = profile
        result.revision = UUID()
        try result.save(file)
        return result
    }

    func possibleMatches(for incoming: [DKBBooking]) -> [UUID: [DKBBooking]] {
        let buckets = Dictionary(grouping: bookings) { "\($0.date)|\($0.cents)" }
        var result = [UUID: [DKBBooking]]()
        for row in incoming {
            guard let id = row.ledgerID, let matches = buckets["\(row.date)|\(row.cents)"] else { continue }
            let candidates = matches.filter { existing in
                if let ref = row.reference, let other = existing.reference, ref != other { return false }
                return existing.content != row.content
            }
            if !candidates.isEmpty { result[id] = candidates }
        }
        return result
    }

    let iban: String
    var bookings: [DKBBooking]

    var accountLabel: String {
        let bank = StatementBank.detect(iban: iban)?.rawValue ?? "Konto"
        return "\(bank) •••• \(iban.suffix(4))"
    }

    func additions(from statement: DKBStatement) throws -> [DKBBooking] {
        guard iban == statement.iban else { throw DKBStatement.Failure.account }
        var counts = Dictionary(grouping: bookings, by: { $0.content }).mapValues(\.count)
        return statement.bookings.filter { booking in
            guard counts[booking.content, default: 0] > 0 else { return true }
            counts[booking.content, default: 0] -= 1
            return false
        }
    }

    static func load(_ file: URL) throws -> Self? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
    }

    func save(_ file: URL) throws {
        var directory = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try JSONEncoder().encode(self).write(to: file, options: [.atomic, .completeFileProtection])
    }
}
