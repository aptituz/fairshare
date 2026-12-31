// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

enum StatementDestination: Codable, Hashable {
    case shared
    case person(Int64)
    case bankAccount(Int64)

    private enum CodingKeys: String, CodingKey {
        case shared
        case person
        case bankAccount
        case savings
    }

    private enum AssociatedKeys: String, CodingKey {
        case _0
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.shared) {
            self = .shared
        } else if container.contains(.person) {
            let nested = try container.nestedContainer(keyedBy: AssociatedKeys.self, forKey: .person)
            self = .person(try nested.decode(Int64.self, forKey: ._0))
        } else if container.contains(.bankAccount) {
            let nested = try container.nestedContainer(keyedBy: AssociatedKeys.self, forKey: .bankAccount)
            self = .bankAccount(try nested.decode(Int64.self, forKey: ._0))
        } else if container.contains(.savings) {
            let nested = try container.nestedContainer(keyedBy: AssociatedKeys.self, forKey: .savings)
            self = .bankAccount(try nested.decode(Int64.self, forKey: ._0))
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown StatementDestination")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .shared:
            _ = container.nestedContainer(keyedBy: AssociatedKeys.self, forKey: .shared)
        case let .person(id):
            var nested = container.nestedContainer(keyedBy: AssociatedKeys.self, forKey: .person)
            try nested.encode(id, forKey: ._0)
        case let .bankAccount(id):
            var nested = container.nestedContainer(keyedBy: AssociatedKeys.self, forKey: .bankAccount)
            try nested.encode(id, forKey: ._0)
        }
    }

    func name(_ persons: [PersonResponse], _ accounts: [BankAccountResponse]) -> String? {
        switch self {
        case .shared: return "Gemeinsam"
        case .person(let id): return persons.first { $0.id == id }?.name
        case .bankAccount(let id): return accounts.first { $0.id == id }?.name
        }
    }

    func owner(_ accounts: [BankAccountResponse]) -> Int64? {
        switch self {
        case .shared: return nil
        case .person(let id): return id
        case .bankAccount(let id): return accounts.first { $0.id == id }?.ownerId
        }
    }

    static func defaultBankAccountName(
        iban: String,
        destination: StatementDestination,
        persons: [PersonResponse]
    ) -> String {
        let bank = StatementBank.detect(iban: iban)?.rawValue ?? "Bankkonto"
        let ownerLabel: String
        switch destination {
        case .shared:
            ownerLabel = "Gemeinsam"
        case let .person(id):
            ownerLabel = persons.first(where: { $0.id == id })?.name ?? "Privat"
        case .bankAccount:
            ownerLabel = "Konto"
        }
        return "\(bank) · \(ownerLabel)"
    }
}

struct StatementLibrary {
    let root: URL
    let scope: String

    var original: URL { root.appendingPathComponent(scope + ".json") }

    func rules(_ url: URL) -> URL {
        url.deletingLastPathComponent()
            .appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-categorization.json")
    }

    func migrateOriginal() throws {
        guard let ledger = try DKBLedger.open(original, legacyRules: rules(original)) else { return }
        let target = file(for: ledger.iban)
        try FileManager.default.moveItem(at: original, to: target)
    }

    func file(for iban: String) -> URL {
        let hash = StatementInbox.scope(server: scope, username: iban)
        return root.appendingPathComponent(scope + "-" + hash + ".json")
    }

    struct Source: Identifiable {
        let id: URL
        let label: String
        let destination: StatementDestination
    }

    // Include rules retained after “Nur Umsätze löschen”, even without a ledger.
    func detachBudgetItem(_ id: Int64, commit: Bool) throws -> Bool {
        guard FileManager.default.fileExists(atPath: root.path) else { return false }
        var changed = false
        for file in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            let name = file.lastPathComponent
            guard name.hasPrefix(scope), name.hasSuffix(".json") else { continue }
            let suffix = String(name.dropFirst(scope.count).dropLast(5))
            guard suffix.wholeMatch(of: #/(-[a-f0-9]{64})?(-categorization)?/#) != nil else { continue }
            if suffix.hasSuffix("-categorization") {
                var profile = try CategorizationProfile.load(file)
                guard profile.detachBudgetItem(id) else { continue }
                if commit { try profile.save(file) }
            } else {
                guard let ledger = try DKBLedger.load(file), var profile = ledger.profile,
                    profile.detachBudgetItem(id)
                else { continue }
                if commit { _ = try DKBLedger.commit(ledger, draft: nil, profile: profile, file: file) }
            }
            changed = true
        }
        return changed
    }

    func ledgers(months: Set<String>) async throws -> [DKBLedger] {
        let urls = try ledgerFiles() + [original]
        return try urls.compactMap { url in
            try Task.checkCancellation()
            guard var ledger = try DKBLedger.load(url) else { return nil }
            ledger.bookings.removeAll { !months.contains(String($0.date.prefix(7))) }
            guard !ledger.bookings.isEmpty else { return nil }
            if ledger.profile == nil { ledger.profile = try CategorizationProfile.load(rules(url)) }
            ledger.profile?.migrateMerchantNames()
            for index in ledger.bookings.indices {
                ledger.bookings[index].readStatementIdentifiers(excluding: ledger.iban)
            }
            return ledger
        }
    }

    func ledgerFiles() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return files.sorted { $0.path < $1.path }.filter { url in
            let name = url.lastPathComponent
            return name.hasPrefix(scope + "-") && name.hasSuffix(".json")
                && name.dropFirst(scope.count + 1).dropLast(5).wholeMatch(of: #/[a-f0-9]{64}/#) != nil
        }
    }

    func sources() throws -> [Source] {
        try ledgerFiles().compactMap { url in
            guard let ledger = try DKBLedger.load(url)
            else { return nil }
            return Source(id: url, label: ledger.accountLabel, destination: ledger.profile?.destination ?? .shared)
        }
    }
}

struct StatementChoice: Identifiable {
    let id = UUID()
    let statement: DKBStatement
    let previous: StatementDestination?
    let existing: Bool
}

struct StatementDestinationPicker: View {
    let store: BudgetStore
    let choice: StatementChoice
    let cancel: () -> Void
    let confirm: (StatementDestination, String?) -> Void
    @State private var selected: StatementDestination?
    @State private var accountName: String
    @State private var hasCustomName = false

    init(
        store: BudgetStore,
        choice: StatementChoice,
        cancel: @escaping () -> Void,
        confirm: @escaping (StatementDestination, String?) -> Void
    ) {
        self.store = store
        self.choice = choice
        self.cancel = cancel
        self.confirm = confirm
        _selected = State(initialValue: choice.previous)
        let initial = choice.previous ?? .shared
        _accountName = State(
            initialValue: StatementDestination.defaultBankAccountName(
                iban: choice.statement.iban,
                destination: initial,
                persons: store.persons
            )
        )
    }

    private var normalizedIBAN: String {
        choice.statement.iban.filter { !$0.isWhitespace }.uppercased()
    }

    private var matchedAccount: BankAccountResponse? {
        store.bankAccounts.first { $0.normalizedIBAN == normalizedIBAN }
    }

    private func selectable(_ target: StatementDestination) -> Bool {
        if let match = matchedAccount?.id { return target == .bankAccount(match) }
        if case let .bankAccount(id) = target {
            return store.bankAccounts.contains { $0.id == id && $0.normalizedIBAN == nil }
        }
        return true
    }

    private var willCreateBankAccount: Bool {
        guard store.supportsBankAccounts, matchedAccount == nil, let selected else { return false }
        switch selected {
        case .shared, .person:
            return true
        case .bankAccount:
            return false
        }
    }

    private var willAttachIBANToSelectedAccount: Bool {
        guard store.supportsBankAccounts, matchedAccount == nil, case let .bankAccount(id) = selected else {
            return false
        }
        return store.bankAccounts.first(where: { $0.id == id })?.normalizedIBAN == nil
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(DKBLedger(iban: choice.statement.iban, bookings: []).accountLabel).bold()
                    Text("\(choice.statement.bookings.count) Umsätze")
                    if let matchedAccount {
                        Label("IBAN erkannt: \(matchedAccount.name)", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                } footer: {
                    Text("Fairshare merkt sich deine Auswahl für diese IBAN beim Speichern auf diesem Gerät.")
                }
                Section {
                    option(.shared, "Gemeinsam")
                    ForEach(store.sortedPersons) { person in
                        if let id = person.id { option(.person(id), person.name) }
                    }
                    if willCreateBankAccount {
                        TextField("Name des neuen Bankkontos", text: $accountName)
                            .onChange(of: accountName) { _, newValue in
                                guard let selected else { return }
                                let suggested = StatementDestination.defaultBankAccountName(
                                    iban: choice.statement.iban,
                                    destination: selected,
                                    persons: store.persons
                                )
                                hasCustomName =
                                    !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    && newValue != suggested
                            }
                    }
                } header: {
                    Text("Budget")
                } footer: {
                    if willCreateBankAccount {
                        Text(
                            "Für die erkannte IBAN wird beim Speichern automatisch ein Bankkonto angelegt und für den Regel-Sync verwendet."
                        )
                    }
                }
                if !store.bankAccounts.isEmpty {
                    Section {
                        ForEach(store.bankAccounts) { account in
                            if let id = account.id {
                                option(.bankAccount(id), account.name + " · " + store.personName(for: account.ownerId))
                            }
                        }
                    } header: {
                        Text("Bankkonten")
                    } footer: {
                        if willAttachIBANToSelectedAccount {
                            Text(
                                "Die erkannte IBAN wird beim Speichern diesem Bankkonto zugeordnet. Regeln werden im Hintergrund synchronisiert."
                            )
                        } else {
                            Text("Es gilt das Budget des Inhabers. Regeln werden im Hintergrund mit dem Konto synchronisiert.")
                        }
                    }
                }
                if choice.existing, selected != (choice.previous ?? .shared), selected != nil {
                    Text("Die Änderung gilt auch für bereits gespeicherte Umsätze dieser IBAN. Bestehende Zuordnungen bleiben erhalten.")
                        .foregroundStyle(.orange)
                }
            }
            .navigationTitle("Konto wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", action: cancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Weiter") {
                        if let selected {
                            let name = willCreateBankAccount ? accountName : nil
                            confirm(selected, name)
                        }
                    }
                    .disabled(selected?.name(store.persons, store.bankAccounts) == nil || selected.map(selectable) != true)
                }
            }
            .onChange(of: matchedAccount?.id, initial: true) { _, id in
                if let id { selected = .bankAccount(id) } else if let target = selected, !selectable(target) { selected = nil }
            }
            .onChange(of: selected) { _, newValue in
                guard let newValue, !hasCustomName else { return }
                accountName = StatementDestination.defaultBankAccountName(
                    iban: choice.statement.iban,
                    destination: newValue,
                    persons: store.persons
                )
            }
        }
        .interactiveDismissDisabled()
    }

    private func option(_ target: StatementDestination, _ name: String) -> some View {
        Button {
            selected = target
        } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if selected == target { Image(systemName: "checkmark") }
            }
        }.disabled(!selectable(target))
            .accessibilityAddTraits(selected == target ? .isSelected : [])
    }
}
